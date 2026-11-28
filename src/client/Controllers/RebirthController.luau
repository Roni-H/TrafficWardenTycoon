--!nonstrict
--[[
    RebirthController - the Promotion window (Util/Window): current rank, the rank ladder,
    what the next promotion needs (level + money) and what starts over / stays. The big
    button asks twice before it calls Rebirth() (RebirthService). Rules: Shared/Rebirth.

    Data: ClientState Level / Money, player attribute Rebirths.
    UiBus: "ToggleRebirth", state "RebirthOpen". The top bar shows the button.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Rebirth = require(Shared:WaitForChild("Rebirth"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local Window = require(Util:WaitForChild("Window"))

local L, K = Locale.get, Locale.token

local GOLD = Color3.fromRGB(255, 200, 40)
local CONFIRM_SECONDS = 4 -- the second press must come within this

local RebirthController = {}

local function rankName(rank)
    return L("rank." .. rank.Id)
end

function RebirthController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local window = Window.new({
        Name = "RebirthMenu",
        Title = K("rebirth.title"),
        Subtitle = K("rebirth.subtitle"),
        Icon = "\u{1F396}\u{FE0F}",
        Accent = GOLD,
        Size = Vector2.new(820, 700),
        OpenKey = "RebirthOpen",
    })
    local scroll = Ui.scroll(window.Content)
    Ui.padding(scroll, 20, 24)

    -- Current rank -------------------------------------------------------------------------
    local current = Ui.card(scroll, { LayoutOrder = 1 })
    Ui.label(current, K("rebirth.current"), 1)
    local currentName = Ui.text(current, "", 26, { Font = Enum.Font.GothamBlack, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 2 })
    local currentBonus = Ui.text(current, "", 15, { Font = Enum.Font.GothamBold, TextColor3 = GOLD, LayoutOrder = 3 })

    -- Ladder -------------------------------------------------------------------------------
    local ladder = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.label(ladder, K("rebirth.ladder"), 1)
    local ladderRows = {}
    for index, rank in Rebirth.Ranks do
        local row = Ui.new("Frame", {
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 46),
            LayoutOrder = index + 1,
            Parent = ladder,
        })
        Ui.corner(row, 10)
        local stroke = Ui.stroke(row, T.CardStroke)
        local name = Ui.text(row, "", 16, {
            Font = Enum.Font.GothamBold,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(0.5, -14, 1, 0),
            TextWrapped = false,
        })
        local info = Ui.text(row, "", 14, {
            Font = Enum.Font.GothamBold,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 0),
            Size = UDim2.new(0.5, -14, 1, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = T.SubText,
            TextWrapped = false,
        })
        ladderRows[index] = { Frame = row, Stroke = stroke, Name = name, Info = info, Rank = rank }
    end

    -- Next rank ----------------------------------------------------------------------------
    local nextCard = Ui.card(scroll, { LayoutOrder = 3 })
    local nextTitle = Ui.text(nextCard, "", 18, { Font = Enum.Font.GothamBlack, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1 })
    local levelValue = Ui.row(nextCard, K("rebirth.req_level"), "", { LayoutOrder = 2 })
    local moneyValue = Ui.row(nextCard, K("rebirth.req_money"), "", { LayoutOrder = 3 })
    Ui.divider(nextCard, 4)
    Ui.label(nextCard, K("rebirth.resets"), 5)
    Ui.text(nextCard, K("rebirth.resets_list"), 14, { TextColor3 = T.Red, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 6 })
    Ui.label(nextCard, K("rebirth.keeps"), 7)
    Ui.text(nextCard, K("rebirth.keeps_list"), 14, { TextColor3 = T.Green, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 8 })
    local reasonText = Ui.text(nextCard, "", 14, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText, LayoutOrder = 9 })

    local remote = Remotes.getFunction("Rebirth")
    local busy, armedUntil = false, 0
    local render
    local button = Ui.button(nextCard, "", function()
        if busy then
            return
        end
        local count = player:GetAttribute("Rebirths") or 0
        if Rebirth.blocker(ClientState.get("Level") or 1, ClientState.get("Money") or 0, count) then
            Sfx.play("Error")
            return
        end
        if os.clock() > armedUntil then
            armedUntil = os.clock() + CONFIRM_SECONDS
            Sfx.play("Select")
            render()
            task.delay(CONFIRM_SECONDS + 0.05, render)
            return
        end
        armedUntil = 0
        busy = true
        render()
        task.spawn(function()
            local ok, result = pcall(remote.InvokeServer, remote)
            busy = false
            if not ok or type(result) ~= "table" then
                window.toast(K("reason.connection"), "bad")
            elseif result.ok then
                local rank = Rebirth.rank(result.rank)
                window.toast(L("rebirth.done", { rank = rankName(rank), x = rank.Multiplier }), "good")
            else
                window.toast(result.reason, "bad")
            end
            render()
        end)
    end, { Variant = "primary", Size = UDim2.new(1, 0, 0, 54), TextSize = 18, LayoutOrder = 10 })

    -- Top rank reached ---------------------------------------------------------------------
    local topCard = Ui.card(scroll, { LayoutOrder = 4 })
    local topText = Ui.text(topCard, "", 17, { Font = Enum.Font.GothamBold, TextColor3 = GOLD, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })

    render = function()
        local count = player:GetAttribute("Rebirths") or 0
        local level = ClientState.get("Level") or 1
        local money = ClientState.get("Money") or 0
        local rank = Rebirth.rank(count)
        local nextRank = Rebirth.nextRank(count)
        local currentIndex = math.clamp(count + 1, 1, #Rebirth.Ranks)

        currentName.Text = rank.Icon .. "  " .. rankName(rank)
        currentBonus.Text = if rank.Multiplier > 1 then L("rebirth.bonus", { x = rank.Multiplier }) else L("rebirth.no_bonus")

        for index, entry in ladderRows do
            local here = index == currentIndex
            local done = index < currentIndex
            entry.Frame.BackgroundColor3 = if here then T.AmberBg elseif done then T.GreenBg else T.Tile
            entry.Stroke.Color = if here then GOLD elseif done then T.Green:Lerp(T.Card, 0.4) else T.CardStroke
            entry.Name.Text = entry.Rank.Icon .. "  " .. rankName(entry.Rank)
            entry.Name.TextColor3 = if done then T.SubText else T.Text
            local parts = { "x" .. tostring(entry.Rank.Multiplier) }
            if entry.Rank.Cost then
                table.insert(parts, Format.money(entry.Rank.Cost))
            end
            entry.Info.Text = table.concat(parts, "  \u{b7}  ")
        end

        nextCard.Visible = nextRank ~= nil
        topCard.Visible = nextRank == nil
        if not nextRank then
            topText.Text = L("rebirth.top", { rank = rankName(rank) })
            return
        end
        nextTitle.Text = L("rebirth.next", { rank = nextRank.Icon .. " " .. rankName(nextRank), x = nextRank.Multiplier })
        local levelOk = level >= Rebirth.RequiredLevel
        local moneyOk = money >= nextRank.Cost
        levelValue.Text = string.format("%d / %d", level, Rebirth.RequiredLevel)
        levelValue.TextColor3 = if levelOk then T.Green else T.Red
        moneyValue.Text = Format.money(math.max(money, 0)) .. " / " .. Format.money(nextRank.Cost)
        moneyValue.TextColor3 = if moneyOk then T.Green else T.Red

        local blockKey, blockArgs = Rebirth.blocker(level, money, count)
        reasonText.Text = if blockKey then L(blockKey, blockArgs) else ""
        reasonText.Visible = blockKey ~= nil
        local armed = os.clock() <= armedUntil
        button.Text = if busy then "..." elseif armed then L("rebirth.confirm") else L("rebirth.button", { rank = rankName(nextRank) })
        button.BackgroundColor3 = if blockKey then T.Tile elseif armed then T.Danger else T.Accent
        button.TextColor3 = if blockKey then T.Muted elseif armed then T.Text else T.OnAccent
    end

    ClientState.observe("Level", render)
    ClientState.observe("Money", render)
    player:GetAttributeChangedSignal("Rebirths"):Connect(render)
    Locale.Changed:Connect(render)
    window.Opened:Connect(function()
        armedUntil = 0
        render()
    end)
    render()

    UiBus.register("ToggleRebirth", window.toggle)
end

return RebirthController
