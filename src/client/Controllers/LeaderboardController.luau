--!nonstrict
--[[
    LeaderboardController - the 🏆 window: the richest player (big, with avatar) and the
    top 10 by money (ClientState "Leaderboard"), each with their rank (rebirths) and level.
    The same lists stand in the HQ Park.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Rebirth = require(Shared:WaitForChild("Rebirth"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L = Locale.get
local GOLD = Color3.fromRGB(255, 205, 60)
local MEDAL = { "\u{1F947}", "\u{1F948}", "\u{1F949}" }

local LeaderboardController = {}

local thumbs = {}
local function thumb(image, userId)
    if thumbs[userId] then
        image.Image = thumbs[userId]
        return
    end
    task.spawn(function()
        local ok, content = pcall(Players.GetUserThumbnailAsync, Players, userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
        if ok then
            thumbs[userId] = content
            if image.Parent then
                image.Image = content
            end
        end
    end)
end

function LeaderboardController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local gui = Ui.new("ScreenGui", { Name = "Leaderboard", ResetOnSpawn = false, IgnoreGuiInset = true, ScreenInsets = Enum.ScreenInsets.None, DisplayOrder = 13, Enabled = false, Parent = player:WaitForChild("PlayerGui") })
    local dim = Ui.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, AutoButtonColor = false, Text = "", Parent = gui })
    local window = Ui.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(620, 640), BackgroundColor3 = T.Surface, Parent = gui })
    Ui.corner(window, 26)
    Ui.stroke(window, GOLD, 2.5)
    local scale = Ui.new("UIScale", { Parent = window })
    Ui.text(window, "\u{1F3C6} " .. L("board.window_title"), 28, { Position = UDim2.fromOffset(26, 20), Size = UDim2.new(1, -110, 0, 36), Font = Enum.Font.FredokaOne, TextWrapped = false })
    local sourceLabel = Ui.text(window, "", 13, { Position = UDim2.fromOffset(26, 58), Size = UDim2.new(1, -110, 0, 18), TextColor3 = T.SubText, TextWrapped = false })
    local closeButton = Ui.button(window, "X", function()
        LeaderboardController.close()
    end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 20), Size = UDim2.fromOffset(48, 48), TextSize = 20 })
    closeButton.Name = "Close"

    -- the richest
    local hero = Ui.new("Frame", { Position = UDim2.fromOffset(26, 90), Size = UDim2.new(1, -52, 0, 120), BackgroundColor3 = Color3.fromRGB(60, 46, 12), Parent = window })
    Ui.corner(hero, 20)
    Ui.stroke(hero, GOLD, 2)
    local heroPic = Ui.new("ImageLabel", { Position = UDim2.fromOffset(16, 12), Size = UDim2.fromOffset(96, 96), BackgroundColor3 = T.Tile, Parent = hero })
    Ui.corner(heroPic, 48)
    Ui.text(hero, "\u{1F451}", 30, { Position = UDim2.fromOffset(78, -6), Size = UDim2.fromOffset(40, 40), TextWrapped = false, ZIndex = 3 })
    Ui.text(hero, L("board.richest"), 14, { Position = UDim2.fromOffset(130, 18), Size = UDim2.new(1, -146, 0, 18), Font = Enum.Font.FredokaOne, TextColor3 = GOLD, TextWrapped = false })
    local heroName = Ui.text(hero, "", 26, { Position = UDim2.fromOffset(130, 40), Size = UDim2.new(1, -146, 0, 32), Font = Enum.Font.FredokaOne, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    local heroMoney = Ui.text(hero, "", 22, { Position = UDim2.fromOffset(130, 76), Size = UDim2.new(0.45, -70, 0, 28), Font = Enum.Font.FredokaOne, TextColor3 = T.Green, TextWrapped = false })
    local heroInfo = Ui.fit(Ui.text(hero, "", 16, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -16, 0, 80),
        Size = UDim2.new(0.55, -70, 0, 22),
        Font = Enum.Font.GothamBold,
        TextColor3 = GOLD,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    }))

    local list = Ui.new("Frame", { Position = UDim2.fromOffset(26, 226), Size = UDim2.new(1, -52, 1, -250), BackgroundTransparency = 1, Parent = window })
    Ui.list(list, 6)
    local rows = {}
    for index = 2, 10 do
        local row = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = T.Card, LayoutOrder = index, Parent = list })
        Ui.corner(row, 12)
        local rank = Ui.text(row, MEDAL[index] or (index .. "."), 18, { Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(40, 40), Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        _ = rank
        local pic = Ui.new("ImageLabel", { Position = UDim2.fromOffset(54, 4), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = T.Tile, Parent = row })
        Ui.corner(pic, 16)
        local name = Ui.text(row, "", 16, { Position = UDim2.fromOffset(96, 0), Size = UDim2.new(1, -356, 1, 0), Font = Enum.Font.GothamBold, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
        local level = Ui.fit(Ui.text(row, "", 14, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -170, 0, 0), Size = UDim2.fromOffset(86, 40), Font = Enum.Font.GothamBold, TextColor3 = T.SubText, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false }))
        local money = Ui.text(row, "", 16, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.fromOffset(150, 40), Font = Enum.Font.FredokaOne, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
        rows[index] = { Row = row, Pic = pic, Name = name, Level = level, Money = money }
    end

    local function render()
        local board = ClientState.get("Leaderboard")
        local top = board and board.Top or {}
        sourceLabel.Text = if board and board.Source == "Global" then L("board.global") else L("board.server")
        local first = top[1]
        heroName.Text = if first then first.Name else "-"
        heroMoney.Text = if first then Format.money(first.Money) else ""
        heroInfo.Text = if first
            then string.format("%s %s  \u{b7}  %s", Rebirth.rank(first.Rebirths).Icon, L("rank." .. Rebirth.rank(first.Rebirths).Id), L("level.n", { level = first.Level or 1 }))
            else ""
        if first then
            thumb(heroPic, first.UserId)
        end
        for index, row in rows do
            local entry = top[index]
            row.Row.Visible = entry ~= nil
            if entry then
                local rank = Rebirth.rank(entry.Rebirths)
                row.Name.Text = rank.Icon .. " " .. entry.Name
                row.Level.Text = L("level.n", { level = entry.Level or 1 })
                row.Money.Text = Format.money(entry.Money)
                row.Row.BackgroundColor3 = if entry.UserId == player.UserId then T.GreenBg else T.Card
                thumb(row.Pic, entry.UserId)
            end
        end
    end
    ClientState.observe("Leaderboard", function()
        if gui.Enabled then
            render()
        end
    end)

    local function fit()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        scale.Scale = math.clamp(math.min((viewport.X - 24) / 620, (viewport.Y - 24) / 640), 0.45, 1.1)
    end
    function LeaderboardController.open()
        fit()
        render()
        gui.Enabled = true
        local target = scale.Scale
        scale.Scale = target * 0.88
        Anim.tween(scale, 0.25, { Scale = target }, Enum.EasingStyle.Back)
        UiBus.set("LeaderboardOpen", true)
    end
    function LeaderboardController.close()
        gui.Enabled = false
        UiBus.set("LeaderboardOpen", false)
    end
    UiBus.register("ToggleLeaderboard", function()
        if gui.Enabled then
            LeaderboardController.close()
        else
            LeaderboardController.open()
        end
    end)
    dim.Activated:Connect(LeaderboardController.close)
    UserInputService.InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode == Enum.KeyCode.Escape and gui.Enabled then
            LeaderboardController.close()
        end
    end)
end

return LeaderboardController
