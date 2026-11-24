--!nonstrict
--[[
    HudController - money / ticket counters (top-left) and message toasts (bottom-centre).
    Reads the server-owned `leaderstats`; never changes game state itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local HudController = {}

local function createLabel(parent, name, position, size, textSize)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.BackgroundTransparency = 1
    label.Position = position
    label.Size = size
    label.Font = Enum.Font.GothamBold
    label.TextSize = textSize
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.6
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = parent
    return label
end

function HudController.start()
    local player = Players.LocalPlayer

    local gui = Instance.new("ScreenGui")
    gui.Name = "Hud"
    gui.ResetOnSpawn = false
    gui.Parent = player:WaitForChild("PlayerGui")

    local panel = Instance.new("Frame")
    panel.Name = "Stats"
    panel.Position = UDim2.fromOffset(16, 16)
    panel.Size = UDim2.fromOffset(230, 66)
    panel.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
    panel.BackgroundTransparency = 0.25
    panel.BorderSizePixel = 0
    panel.Parent = gui
    Instance.new("UICorner").Parent = panel

    local moneyLabel = createLabel(panel, "Money", UDim2.fromOffset(12, 6), UDim2.new(1, -24, 0, 28), 24)
    local ticketLabel = createLabel(panel, "Tickets", UDim2.fromOffset(12, 36), UDim2.new(1, -24, 0, 22), 16)
    moneyLabel.TextColor3 = Color3.fromRGB(120, 255, 150)

    local toast = createLabel(
        gui,
        "Toast",
        UDim2.new(0.5, 0, 1, -110),
        UDim2.fromOffset(460, 40),
        22
    )
    toast.AnchorPoint = Vector2.new(0.5, 1)
    toast.TextXAlignment = Enum.TextXAlignment.Center
    toast.TextTransparency = 1
    toast.TextStrokeTransparency = 1

    local toastId = 0
    local function showToast(message)
        toastId += 1
        local myId = toastId
        toast.Text = message
        toast.TextTransparency = 0
        toast.TextStrokeTransparency = 0.6
        task.delay(2.5, function()
            if toastId == myId then
                TweenService:Create(toast, TweenInfo.new(0.5), {
                    TextTransparency = 1,
                    TextStrokeTransparency = 1,
                }):Play()
            end
        end)
    end

    Remotes.get("Notify").OnClientEvent:Connect(function(message)
        if type(message) == "string" then
            showToast(message)
        end
    end)

    -- Bind counters to the server-owned leaderstats.
    local leaderstats = player:WaitForChild("leaderstats")
    local money = leaderstats:WaitForChild("Money")
    local tickets = leaderstats:WaitForChild("Tickets")

    local function refresh()
        moneyLabel.Text = Format.money(money.Value)
        ticketLabel.Text = "Tickets issued: " .. tickets.Value
    end
    money:GetPropertyChangedSignal("Value"):Connect(refresh)
    tickets:GetPropertyChangedSignal("Value"):Connect(refresh)
    refresh()
end

return HudController
