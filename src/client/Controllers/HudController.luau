--!nonstrict
--[[
    HudController - money, tickets and level (top-left), level-up banner (top-centre) and
    message toasts (bottom-centre).
    Reads ClientState; never changes game state itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Util = script.Parent.Parent:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))

local L, K = Locale.get, Locale.token
local BANNER_SECONDS = 6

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
    panel.Size = UDim2.fromOffset(230, 104)
    panel.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
    panel.BackgroundTransparency = 0.25
    panel.BorderSizePixel = 0
    panel.Parent = gui
    Instance.new("UICorner").Parent = panel

    local moneyLabel = createLabel(panel, "Money", UDim2.fromOffset(12, 6), UDim2.new(1, -24, 0, 28), 24)
    local ticketLabel = createLabel(panel, "Tickets", UDim2.fromOffset(12, 36), UDim2.new(1, -24, 0, 22), 16)
    local levelLabel = createLabel(panel, "Level", UDim2.fromOffset(12, 62), UDim2.new(1, -24, 0, 20), 14)
    local xpBar = Instance.new("Frame")
    xpBar.Name = "XpBar"
    xpBar.Position = UDim2.fromOffset(12, 86)
    xpBar.Size = UDim2.new(1, -24, 0, 8)
    xpBar.BackgroundColor3 = Color3.fromRGB(50, 58, 80)
    xpBar.BorderSizePixel = 0
    xpBar.Parent = panel
    Instance.new("UICorner").Parent = xpBar
    local xpFill = Instance.new("Frame")
    xpFill.Name = "Fill"
    xpFill.Size = UDim2.fromScale(0, 1)
    xpFill.BackgroundColor3 = Color3.fromRGB(240, 190, 60)
    xpFill.BorderSizePixel = 0
    xpFill.Parent = xpBar
    Instance.new("UICorner").Parent = xpFill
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
        toast.Text = Locale.resolve(message)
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
        if Locale.isToken(message) then
            showToast(message)
        end
    end)

    moneyLabel.Text = "..."
    ClientState.observe("Money", function(money)
        moneyLabel.Text = Format.money(money)
    end)
    ClientState.observe("TotalTickets", function(tickets)
        Locale.bind(ticketLabel, "Text", K("hud.tickets", { n = tickets }))
    end)

    local function showLevel()
        local level, xp = ClientState.get("Level"), ClientState.get("XP")
        if not level or not xp then
            return
        end
        local needed = Progression.xpForNext(level)
        levelLabel.Text = L("level.n", { level = level }) .. (if needed then string.format("  ·  %d / %d XP", xp, needed) else "")
        TweenService:Create(xpFill, TweenInfo.new(0.3), {
            Size = UDim2.fromScale(if needed then xp / needed else 1, 1),
        }):Play()
    end
    ClientState.observe("Level", showLevel)
    ClientState.observe("XP", showLevel)
    Locale.Changed:Connect(showLevel)

    -- Level-up banner: the new level and what it opened.
    local banner = Instance.new("Frame")
    banner.Name = "LevelUp"
    banner.AnchorPoint = Vector2.new(0.5, 0)
    banner.Position = UDim2.new(0.5, 0, 0, 24)
    banner.Size = UDim2.fromOffset(340, 0)
    banner.AutomaticSize = Enum.AutomaticSize.Y
    banner.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
    banner.BackgroundTransparency = 0.1
    banner.BorderSizePixel = 0
    banner.Visible = false
    banner.Parent = gui
    Instance.new("UICorner").Parent = banner
    local bannerStroke = Instance.new("UIStroke")
    bannerStroke.Color = Color3.fromRGB(240, 190, 60)
    bannerStroke.Thickness = 2
    bannerStroke.Parent = banner
    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 12)
    padding.PaddingBottom = UDim.new(0, 12)
    padding.Parent = banner
    Instance.new("UIListLayout").Parent = banner
    local title = createLabel(banner, "Title", UDim2.new(), UDim2.new(1, 0, 0, 34), 26)
    title.TextXAlignment = Enum.TextXAlignment.Center
    title.TextColor3 = Color3.fromRGB(255, 214, 90)
    local list = createLabel(banner, "Unlocks", UDim2.new(), UDim2.fromScale(1, 0), 16)
    list.AutomaticSize = Enum.AutomaticSize.Y
    list.TextXAlignment = Enum.TextXAlignment.Center
    list.TextWrapped = true

    local bannerId = 0
    Remotes.get("LevelUp").OnClientEvent:Connect(function(level)
        bannerId += 1
        local myId = bannerId
        title.Text = "⭐ " .. Locale.upper(L("level.n", { level = level }))
        list.Text = table.concat(Progression.unlocksAt(level), "\n")
        banner.Visible = true
        Sfx.play("Success")
        task.delay(BANNER_SECONDS, function()
            if bannerId == myId then
                banner.Visible = false
            end
        end)
    end)
end

return HudController
