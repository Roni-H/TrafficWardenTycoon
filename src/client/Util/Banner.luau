--!nonstrict
--[[
    Banner - a big short message in the upper middle of the screen: a title and up to two
    lines under it. It pops in, stays a moment and fades out (RepairController's repairs,
    SecretController's secrets).

        Banner.show(titleToken, subtitleToken, { Hint = token?, Seconds = 2.8, Color = Color3? })
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local YELLOW = Color3.fromRGB(255, 204, 0)
local HINT = Color3.fromRGB(170, 225, 255)

local Banner = {}

local function tween(object, seconds, goal, style)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

function Banner.show(title, subtitle, options)
    options = options or {}
    local gui = Instance.new("ScreenGui")
    gui.Name = "Banner"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 40
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
    local group = Instance.new("CanvasGroup")
    group.AnchorPoint = Vector2.new(0.5, 0.5)
    group.Position = UDim2.fromScale(0.5, 0.3)
    group.Size = UDim2.fromOffset(680, if options.Hint then 150 else 110)
    group.BackgroundTransparency = 1
    group.GroupTransparency = 1
    group.Parent = gui
    local scale = Instance.new("UIScale")
    scale.Scale = 0.7
    scale.Parent = group
    local function line(token, size, y, color, font)
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Position = UDim2.fromOffset(0, y)
        label.Size = UDim2.new(1, 0, 0, size + 10)
        label.Font = font
        label.TextSize = size
        label.TextColor3 = color
        label.TextWrapped = true
        label.TextStrokeTransparency = 0.35
        label.TextStrokeColor3 = Color3.fromRGB(10, 12, 20)
        Locale.bind(label, "Text", token)
        label.Parent = group
    end
    line(title, 52, 0, options.Color or YELLOW, Enum.Font.FredokaOne)
    if subtitle then
        line(subtitle, 20, 66, Color3.new(1, 1, 1), Enum.Font.GothamBold)
    end
    if options.Hint then
        line(options.Hint, 19, 100, HINT, Enum.Font.GothamBold)
    end
    local camera = Workspace.CurrentCamera
    local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
    local fit = math.clamp(math.min(viewport.X / 740, viewport.Y / 420), 0.5, 1.2)
    tween(group, 0.25, { GroupTransparency = 0 })
    tween(scale, 0.5, { Scale = fit }, Enum.EasingStyle.Back)
    task.delay(options.Seconds or 2.8, function()
        tween(group, 0.4, { GroupTransparency = 1 }).Completed:Wait()
        gui:Destroy()
    end)
end

return Banner
