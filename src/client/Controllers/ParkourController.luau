--!nonstrict
--[[
    ParkourController - the Sky Runner HUD (ParkourService tells it what happens):

      start       a bar at the top: the running clock, checkpoints reached, and two buttons:
                  back to the last checkpoint (fell off) and leave (down to the street)
      checkpoint  the counter ticks up with a chime
      finish      a big banner with the time / best time, confetti and a fanfare; the first
                  climb also says what it unlocked
      leave       the bar goes away

    The clock runs here from the moment the server said "start"; the server keeps its own.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Sfx = require(Util:WaitForChild("Sfx"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local L, K = Locale.get, Locale.token
local RGB = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local SKY = RGB(110, 190, 255)

local FAMILY = "rbxasset://fonts/families/GothamSSm.json"
local HEAVY = Font.new(FAMILY, Enum.FontWeight.Heavy)
local TITLE = Font.new(FAMILY, Enum.FontWeight.Heavy, Enum.FontStyle.Italic)

local ParkourController = {}

local function clock(seconds)
    seconds = math.max(seconds, 0)
    return string.format("%d:%04.1f", seconds // 60, seconds % 60)
end

function ParkourController.start()
    local player = Players.LocalPlayer
    local gui = Ui.new("ScreenGui", {
        Name = "ParkourHud",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 6,
        Parent = player:WaitForChild("PlayerGui"),
    })

    -- the bar while climbing
    local bar = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 64),
        Size = UDim2.fromOffset(520, 64),
        BackgroundColor3 = RGB(10, 18, 32),
        BackgroundTransparency = 0.1,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(bar, 18)
    Ui.stroke(bar, SKY, 2)
    Ui.new("UISizeConstraint", { MaxSize = Vector2.new(520, 64), Parent = bar })
    local title = Ui.text(bar, "", 14, { Position = UDim2.fromOffset(18, 7), Size = UDim2.fromOffset(260, 18), Font = Enum.Font.FredokaOne, TextColor3 = SKY, TextWrapped = false })
    title.FontFace = HEAVY
    local time = Ui.text(bar, "0:00.0", 28, { Position = UDim2.fromOffset(18, 24), Size = UDim2.fromOffset(140, 32), TextWrapped = false })
    time.FontFace = TITLE
    local progress = Ui.text(bar, "", 16, { Position = UDim2.fromOffset(150, 30), Size = UDim2.fromOffset(110, 24), TextColor3 = RGB(200, 220, 240), TextWrapped = false })
    progress.FontFace = HEAVY

    local action = Remotes.getFunction("ParkourAction")
    local busy = false
    local function smallButton(text, color, x, name)
        local button = Ui.new("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, x, 0.5, 0),
            Size = UDim2.fromOffset(118, 40),
            BackgroundColor3 = color,
            AutoButtonColor = true,
            Text = "",
            TextSize = 13,
            TextColor3 = WHITE,
            Parent = bar,
        })
        button.FontFace = HEAVY
        Ui.corner(button, 12)
        Locale.bind(button, "Text", text)
        button.Activated:Connect(function()
            if busy then
                return
            end
            busy = true
            Anim.pop(button)
            task.spawn(function()
                pcall(action.InvokeServer, action, name)
                busy = false
            end)
        end)
        return button
    end
    smallButton(K("parkour.back"), RGB(40, 110, 200), -140, "checkpoint")
    smallButton(K("parkour.leave"), RGB(150, 40, 50), -14, "leave")

    -- the finish banner
    local banner = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.32),
        Size = UDim2.fromOffset(620, 170),
        BackgroundColor3 = WHITE,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(banner, 26)
    Ui.stroke(banner, RGB(255, 220, 110), 3)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(RGB(40, 110, 210), RGB(12, 30, 80)), Parent = banner })
    local bannerTitle = Ui.text(banner, "", 38, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 46), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    bannerTitle.FontFace = TITLE
    Ui.new("UIStroke", { Thickness = 2.5, Color = RGB(10, 20, 50), Parent = bannerTitle })
    local bannerTime = Ui.text(banner, "", 22, { Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 30), TextColor3 = RGB(255, 230, 140), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    bannerTime.FontFace = HEAVY
    local bannerInfo = Ui.text(banner, "", 15, { Position = UDim2.fromOffset(24, 108), Size = UDim2.new(1, -48, 0, 48), TextColor3 = RGB(220, 232, 250), TextXAlignment = Enum.TextXAlignment.Center })
    local bannerScale = Ui.new("UIScale", { Parent = banner })

    local startedAt, reached, total = nil, 0, 7
    local function paint()
        title.Text = Locale.upper(L("parkour.title"))
        progress.Text = "\u{1F6A9} " .. reached .. " / " .. total
    end
    Locale.Changed:Connect(paint)

    local function confetti()
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root then
            return
        end
        local attachment = Instance.new("Attachment")
        attachment.Position = Vector3.new(0, 3, 0)
        attachment.Parent = root
        local emitter = Instance.new("ParticleEmitter")
        emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        emitter.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, RGB(255, 80, 120)),
            ColorSequenceKeypoint.new(0.33, RGB(255, 220, 60)),
            ColorSequenceKeypoint.new(0.66, RGB(80, 220, 140)),
            ColorSequenceKeypoint.new(1, RGB(90, 160, 255)),
        })
        emitter.Lifetime = NumberRange.new(1.2, 2)
        emitter.Speed = NumberRange.new(14, 24)
        emitter.SpreadAngle = Vector2.new(60, 60)
        emitter.Acceleration = Vector3.new(0, -20, 0)
        emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0.2) })
        emitter.LightEmission = 0.6
        emitter.Enabled = false
        emitter.Parent = attachment
        emitter:Emit(120)
        task.delay(3, function()
            attachment:Destroy()
        end)
    end

    Remotes.get("Parkour").OnClientEvent:Connect(function(kind, info)
        info = type(info) == "table" and info or {}
        if kind == "start" then
            startedAt, reached, total = os.clock(), 0, info.Total or total
            bar.Visible = true
            paint()
            Anim.pop(bar)
            Sfx.play("Select")
        elseif kind == "checkpoint" then
            reached = info.Index or reached
            total = info.Total or total
            paint()
            Anim.pop(progress)
            Sfx.playPitched("Success", 1 + reached * 0.04)
        elseif kind == "finish" then
            startedAt = nil
            bar.Visible = false
            bannerTitle.Text = Locale.upper(L(if info.First then "parkour.done_first" else "parkour.done"))
            bannerTime.Text = L(if info.NewBest then "parkour.time_best" else "parkour.time", { time = clock(info.Seconds or 0), best = clock(info.Best or 0) })
            bannerInfo.Text = L(if info.First then "parkour.unlocked" else "parkour.again")
            banner.Visible = true
            bannerScale.Scale = 0.3
            Anim.tween(bannerScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            Sfx.play("LevelUp")
            confetti()
            task.delay(7, function()
                banner.Visible = false
            end)
        elseif kind == "leave" then
            startedAt = nil
            bar.Visible = false
        end
    end)

    RunService.RenderStepped:Connect(FrameBudget.wrap("Parkour", function()
        if startedAt then
            time.Text = clock(os.clock() - startedAt)
        end
    end))
end

return ParkourController
