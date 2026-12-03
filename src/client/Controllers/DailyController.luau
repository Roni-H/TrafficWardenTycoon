--!nonstrict
--[[
    DailyController - the daily login reward window: seven day cards (day 7 is the big
    golden one), today's card glows, CLAIM pays out with confetti. Opens by itself when the
    server says a reward is waiting (remote DailyRewardOpen), or from the 🎁 button.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Gear = require(Shared:WaitForChild("Gear"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local PopupGate = require(Util:WaitForChild("PopupGate"))
local Config = require(Shared:WaitForChild("Config"))

local L, K = Locale.get, Locale.token
local GOLD = Color3.fromRGB(255, 200, 50)
local PINK = Color3.fromRGB(255, 110, 170)
local CONFETTI = { Color3.fromRGB(255, 214, 60), Color3.fromRGB(80, 230, 120), Color3.fromRGB(90, 170, 255), Color3.fromRGB(255, 110, 170), Color3.fromRGB(255, 150, 60) }

local DailyController = {}

function DailyController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local Kit = Ui.Kit -- Computer/ShopKit
    local gui = Ui.new("ScreenGui", {
        Name = "DailyReward",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        -- the dim reaches every edge, under a phone's notch too (the window is centred)
        ScreenInsets = Enum.ScreenInsets.None,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 14,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local dim = Ui.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, AutoButtonColor = false, Text = "", Parent = gui })
    -- bright shop look (Computer/ShopKit "Bright theme")
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    local window = Ui.new("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(900, 470),
        BackgroundColor3 = WHITE,
        Active = true,
        Parent = gui,
    })
    Ui.corner(window, 24)
    Kit.ink(window, 4)
    local scale = Ui.new("UIScale", { Parent = window })
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(B.Body, B.BodyDeep), Parent = window })
    Kit.pattern(window)
    local header = Ui.new("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 86), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = window })
    Ui.corner(header, 24)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(236, 84, 156), Color3.fromRGB(200, 40, 122)), Parent = header })
    Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -24), Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = Color3.fromRGB(206, 48, 128), BorderSizePixel = 0, Parent = header })
    Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = B.Ink, BorderSizePixel = 0, ZIndex = 3, Parent = header })
    Kit.icon(window, "gift", 96, { Position = UDim2.fromOffset(-12, -20), Rotation = -10, ZIndex = 6 })
    local titleLabel = Kit.fitText(Kit.title(window, "", 34, { Position = UDim2.fromOffset(96, 8), Size = UDim2.new(1, -180, 0, 42), ZIndex = 4 }), 18)
    local subtitle = Ui.fit(Ui.text(window, "", 16, { Position = UDim2.fromOffset(98, 52), Size = UDim2.new(1, -180, 0, 22), Font = Enum.Font.GothamBold, TextColor3 = B.Ink, TextWrapped = false, ZIndex = 4 }))
    Kit.closeX(window, function()
        DailyController.close()
    end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 20), ZIndex = 5 })

    local row = Ui.new("Frame", { Position = UDim2.fromOffset(19, 104), Size = UDim2.new(1, -38, 0, 230), BackgroundTransparency = 1, Parent = window })
    local cards = {}
    local x = 0
    for day = 1, 7 do
        local big = day == 7
        local width = if big then 178 else 104
        local card, stroke = Kit.brightCard(row, if big then B.Gold else Kit.CardColors[(day - 1) % #Kit.CardColors + 1], {
            Name = "Day" .. day,
            Position = UDim2.fromOffset(x, if big then 0 else 20),
            Size = UDim2.fromOffset(width, if big then 230 else 190),
        })
        x += width + 10
        local dayLabel = Kit.fitText(Kit.title(card, "", if big then 19 else 16, { Position = UDim2.fromOffset(4, 7), Size = UDim2.new(1, -8, 0, 24), TextXAlignment = Enum.TextXAlignment.Center }), 12)
        local artSize = if big then 78 else 56
        local art = Ui.new("Frame", { Name = "Art", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, if big then 38 else 34), Size = UDim2.fromOffset(artSize, artSize), Parent = card })
        Kit.sunburst(art, { Size = UDim2.fromScale(2.2, 2.2), Strength = 0.26, Spin = if big then 40 else nil })
        local amount = Kit.fitText(Kit.title(card, "", if big then 24 else 19, { Position = UDim2.fromOffset(6, if big then 118 else 92), Size = UDim2.new(1, -12, 0, if big then 30 else 26), TextXAlignment = Enum.TextXAlignment.Center }), 12)
        local extra = Kit.note(card, "", if big then 15 else 14, { Position = UDim2.fromOffset(6, if big then 152 else 122), Size = UDim2.new(1, -12, 0, if big then 70 else 60), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top })
        Ui.new("UITextSizeConstraint", { MaxTextSize = if big then 15 else 14, MinTextSize = 11, Parent = extra })
        extra.TextScaled = true
        local check = Kit.title(card, "\u{2714}", 44, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = B.GreenDeep, BackgroundTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 8 })
        Ui.corner(check, 16)
        if big then
            Kit.pulse(art, 0.08, 0.8) -- the big prize moves a little
        end
        cards[day] = { Card = card, Stroke = stroke, Art = art, DayLabel = dayLabel, Day = day, Amount = amount, Extra = extra, Check = check, Big = big }
    end

    local claim = Kit.priceButton(window, function()
        DailyController.claim()
    end, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.fromOffset(360, 62), TextSize = 24 })
    claim.Name = "Claim"

    local state = nil
    local function render()
        state = ClientState.get("Daily")
        if not state then
            return
        end
        titleLabel.Text = L("daily.title")
        subtitle.Text = L("daily.subtitle")
        for day, entry in cards do
            local reward = state.Rewards[day] or {}
            entry.DayLabel.Text = L("daily.day", { day = day })
            -- drawn art (ShopKit): crown = a car, bolt = a boost, coin = big money, cash
            local artId = if reward.Car then "crown" elseif reward.Boost then "bolt" elseif day >= 5 then "coin" else "cash"
            if entry.ArtId ~= artId then
                entry.ArtId = artId
                local old = entry.Art:FindFirstChild("Picture")
                if old then
                    old:Destroy()
                end
                Kit.icon(entry.Art, artId, entry.Art.Size.X.Offset, { Name = "Picture", Size = UDim2.fromScale(1, 1), Rotation = -6, ZIndex = 2 })
            end
            entry.Amount.Text = Format.money(reward.Money or 0)
            local extras = {}
            if reward.Boost then
                table.insert(extras, L("daily.boost", { x = reward.Boost.Multiplier, min = reward.Boost.Minutes }))
            end
            if reward.Xp then
                table.insert(extras, "+" .. reward.Xp .. " XP")
            end
            if reward.Car then
                table.insert(extras, L("gear." .. reward.Car))
            end
            entry.Extra.Text = table.concat(extras, "\n")
            local claimed = day < state.Day or (day == state.Day and not state.CanClaim)
            local today = day == state.Day and state.CanClaim
            entry.Check.Visible = claimed
            entry.Stroke.Color = if today then WHITE else B.Ink
            entry.Stroke.Thickness = if today then 5 else 3
        end
        if state.CanClaim then
            Kit.setPrice(claim, "buy", "\u{1F381}  " .. L("daily.claim", { day = state.Day }))
        else
            Kit.setPrice(claim, "locked", claim.Text)
        end
    end
    ClientState.observe("Daily", render)

    -- countdown on the button when today's reward is taken
    task.spawn(function()
        while true do
            task.wait(1)
            if gui.Enabled and state and not state.CanClaim then
                local left = math.max((state.SecondsToNext or 0) - math.floor(os.clock() - (state.ReceivedAt or os.clock())), 0)
                claim.Text = L("daily.next", { time = string.format("%d:%02d:%02d", left // 3600, (left % 3600) // 60, left % 60) })
            end
        end
    end)
    ClientState.observe("Daily", function(value)
        if value then
            value.ReceivedAt = os.clock()
        end
    end)

    local function confetti(parent, amount)
        for _ = 1, amount do
            local bit = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.55),
                Size = UDim2.fromOffset(math.random(10, 16), math.random(6, 10)),
                Rotation = math.random(0, 360),
                BackgroundColor3 = CONFETTI[math.random(#CONFETTI)],
                BorderSizePixel = 0,
                ZIndex = 20,
                Parent = parent,
            })
            local angle = math.random() * math.pi * 2
            local power = 0.3 + math.random() * 0.4
            Anim.tween(bit, 1 + math.random() * 0.5, {
                Position = UDim2.fromScale(0.5 + math.cos(angle) * power, 0.55 + math.sin(angle) * power * 0.8 + 0.3),
                Rotation = bit.Rotation + math.random(-360, 360),
                BackgroundTransparency = 1,
            }, Enum.EasingStyle.Quad)
            task.delay(1.6, function()
                bit:Destroy()
            end)
        end
    end

    local busy = false
    function DailyController.claim()
        if busy or not state or not state.CanClaim then
            Sfx.play("Error")
            return
        end
        busy = true
        local remote = Remotes.getFunction("DailyClaim")
        local ok, result = pcall(remote.InvokeServer, remote)
        busy = false
        if not ok or type(result) ~= "table" then
            UiBus.call("Toast", K("reason.connection"), "bad")
            return
        end
        if result.ok then
            Sfx.play("Cash")
            Sfx.play("LevelUp")
            confetti(window, if result.day == 7 then 90 else 45)
            local entry = cards[result.day]
            if entry then
                Anim.pop(entry.Card)
            end
            UiBus.call("Toast", result.reason, "good")
            task.delay(2.2, function()
                DailyController.close()
            end)
        elseif result.reason then
            UiBus.call("Toast", result.reason, "bad")
        end
    end

    local function fit()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        -- The window fits under Roblox's top bar (menu / chat buttons), with room for the gift
        -- that pokes out of its top-left corner; phones keep some of the game visible around it.
        local phone = viewport.Y < Kit.CompactHeight
        local inset = GuiService:GetGuiInset().Y
        local margin = if phone then 12 else 24
        local width = viewport.X - (if phone then 120 else 24)
        local height = viewport.Y - inset - margin * 2 - 20
        scale.Scale = math.clamp(math.min(width / 900, height / 470), 0.45, 1.15)
        window.Position = UDim2.new(0.5, 0, 0.5, math.floor((inset + 20 * scale.Scale) / 2))
        Kit.textScale(window, if scale.Scale < 0.95 then 1 else scale.Scale)
        Kit.readable(window, scale.Scale)
    end
    function DailyController.open()
        if gui.Enabled then
            return
        end
        fit()
        render()
        gui.Enabled = true
        local target = scale.Scale
        scale.Scale = target * 0.85
        Anim.tween(scale, 0.3, { Scale = target }, Enum.EasingStyle.Back)
        Sfx.play("Notify")
        UiBus.set("DailyOpen", true)
    end
    function DailyController.close()
        gui.Enabled = false
        UiBus.set("DailyOpen", false)
    end
    UiBus.register("ToggleDaily", function()
        if gui.Enabled then
            DailyController.close()
        else
            DailyController.open()
        end
    end)
    dim.Activated:Connect(DailyController.close)
    UserInputService.InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode == Enum.KeyCode.Escape and gui.Enabled then
            DailyController.close()
        end
    end)

    -- the server asks to show it (a reward is waiting): after a little play (Config.Popups),
    -- never on top of the Starter Pack offer
    Remotes.get("DailyRewardOpen").OnClientEvent:Connect(function()
        task.spawn(function()
            -- steps aside if the player starts an inspection while it is up (PopupGate.show)
            PopupGate.show(Config.Popups.DailyAfterSeconds, { "StarterOpen" }, DailyController.open, DailyController.close, function()
                return gui.Enabled
            end)
        end)
    end)
    local _ = RunService
    _ = Gear
end

return DailyController
