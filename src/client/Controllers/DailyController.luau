--!nonstrict
--[[
    DailyController - the daily login reward window: seven day cards (day 7 is the big
    golden one), today's card glows, CLAIM pays out with confetti. Opens by itself when the
    server says a reward is waiting (remote DailyRewardOpen), or from the 🎁 button.
]]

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

local L, K = Locale.get, Locale.token
local GOLD = Color3.fromRGB(255, 200, 50)
local PINK = Color3.fromRGB(255, 110, 170)
local CONFETTI = { Color3.fromRGB(255, 214, 60), Color3.fromRGB(80, 230, 120), Color3.fromRGB(90, 170, 255), Color3.fromRGB(255, 110, 170), Color3.fromRGB(255, 150, 60) }

local DailyController = {}

function DailyController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local gui = Ui.new("ScreenGui", {
        Name = "DailyReward",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 14,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local dim = Ui.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, AutoButtonColor = false, Text = "", Parent = gui })
    local window = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(900, 470),
        BackgroundColor3 = T.Surface,
        Parent = gui,
    })
    Ui.corner(window, 26)
    Ui.stroke(window, PINK, 2.5)
    local scale = Ui.new("UIScale", { Parent = window })
    Ui.text(window, "\u{1F381} " .. L("daily.title"), 30, { Position = UDim2.fromOffset(28, 20), Size = UDim2.new(1, -120, 0, 38), Font = Enum.Font.GothamBlack, TextWrapped = false })
    local subtitle = Ui.text(window, "", 15, { Position = UDim2.fromOffset(28, 60), Size = UDim2.new(1, -120, 0, 22), TextColor3 = T.SubText, TextWrapped = false })
    local closeButton = Ui.button(window, "X", function()
        DailyController.close()
    end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 20), Size = UDim2.fromOffset(48, 48), TextSize = 20 })
    closeButton.Name = "Close"

    local row = Ui.new("Frame", { Position = UDim2.fromOffset(28, 104), Size = UDim2.new(1, -56, 0, 230), BackgroundTransparency = 1, Parent = window })
    local cards = {}
    local x = 0
    for day = 1, 7 do
        local big = day == 7
        local width = if big then 178 else 104
        local card = Ui.new("Frame", { Position = UDim2.fromOffset(x, if big then 0 else 20), Size = UDim2.fromOffset(width, if big then 230 else 190), BackgroundColor3 = T.Card, Parent = row })
        x += width + 10
        Ui.corner(card, 18)
        local stroke = Ui.stroke(card, T.CardStroke, 2)
        Ui.text(card, L("daily.day", { day = day }), if big then 17 else 13, { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 20), Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if big then GOLD else T.SubText, TextWrapped = false })
        local icon = Ui.text(card, "", if big then 58 else 40, { Position = UDim2.fromOffset(0, if big then 40 else 36), Size = UDim2.new(1, 0, 0, if big then 74 else 54), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        local amount = Ui.text(card, "", if big then 20 else 15, { Position = UDim2.fromOffset(6, if big then 118 else 94), Size = UDim2.new(1, -12, 0, if big then 26 else 22), Font = Enum.Font.GothamBlack, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        Ui.fit(amount)
        local extra = Ui.text(card, "", if big then 13 else 11, { Position = UDim2.fromOffset(6, if big then 148 else 120), Size = UDim2.new(1, -12, 0, if big then 70 else 54), TextColor3 = T.SubText, TextXAlignment = Enum.TextXAlignment.Center })
        local check = Ui.text(card, "\u{2714}", 40, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(20, 60, 36), BackgroundTransparency = 0.25, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = 4 })
        Ui.corner(check, 18)
        if big then
            local glow = Ui.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(90, 70, 20), Color3.fromRGB(40, 30, 10)), Rotation = 90, Parent = card })
            _ = glow
            card.BackgroundColor3 = Color3.new(1, 1, 1)
        end
        cards[day] = { Card = card, Stroke = stroke, Icon = icon, Amount = amount, Extra = extra, Check = check, Big = big }
    end

    local claim = Ui.button(window, "", function()
        DailyController.claim()
    end, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.fromOffset(340, 60), TextSize = 22, BackgroundColor3 = T.GreenBg, TextColor3 = T.Green })
    claim.Name = "Claim"
    claim.Font = Enum.Font.GothamBlack

    local state = nil
    local function render()
        state = ClientState.get("Daily")
        if not state then
            return
        end
        subtitle.Text = L("daily.subtitle")
        for day, entry in cards do
            local reward = state.Rewards[day] or {}
            entry.Icon.Text = if reward.Car then "\u{1F451}" elseif reward.Boost then "\u{26A1}" elseif day >= 5 then "\u{1F4B0}" else "\u{1F4B5}"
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
            entry.Stroke.Color = if today then GOLD elseif entry.Big then GOLD:Lerp(T.Card, 0.4) else T.CardStroke
            entry.Stroke.Thickness = if today then 4 else 2
        end
        if state.CanClaim then
            claim.Text = "\u{1F381}  " .. L("daily.claim", { day = state.Day })
            claim.BackgroundColor3 = T.GreenBg
            claim.TextColor3 = T.Green
        else
            claim.BackgroundColor3 = T.Tile
            claim.TextColor3 = T.Muted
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
        scale.Scale = math.clamp(math.min((viewport.X - 24) / 900, (viewport.Y - 24) / 470), 0.45, 1.15)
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

    -- the server asks to show it (a reward is waiting); wait for the intro / other popups
    Remotes.get("DailyRewardOpen").OnClientEvent:Connect(function()
        task.spawn(function()
            task.wait(1)
            while UiBus.get("IntroPlaying") do
                task.wait(0.5)
            end
            -- brand-new players first get hooked: no pop-ups until the guide has shown the office and property
            while true do
                local tutorial = ClientState.get("Tutorial")
                local busy = UiBus.get("TabletOpen") or UiBus.get("UpgradesOpen") or UiBus.get("CarsOpen")
                    or UiBus.get("PhoneOpen") or UiBus.get("ComputerOpen")
                if not busy and not (tutorial and tutorial.Step and tutorial.Step <= 6) then -- 6 = Property (TutorialService.STEPS)
                    break
                end
                task.wait(1)
            end
            -- the Starter Pack offer comes first; the daily reward right after it
            task.wait(4)
            while UiBus.get("StarterOpen") do
                task.wait(0.5)
            end
            task.wait(0.8)
            DailyController.open()
        end)
    end)
    local _ = RunService
    _ = Gear
end

return DailyController
