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
    local Kit = Ui.Kit -- Computer/ShopKit
    -- bright shop look (Computer/ShopKit "Bright theme")
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    local GOOD, BAD = Color3.fromRGB(196, 255, 150), Color3.fromRGB(255, 196, 196)
    local window = Window.new({
        Name = "RebirthMenu",
        Title = K("rebirth.title"),
        Subtitle = K("rebirth.subtitle"),
        Icon = "\u{1F396}\u{FE0F}",
        Art = "crown",
        Accent = GOLD,
        Header = Color3.fromRGB(170, 110, 255),
        Size = Vector2.new(820, 700),
        OpenKey = "RebirthOpen",
    })
    local scroll = Ui.scroll(window.Content)
    Ui.padding(scroll, 20, 24)
    local function stack(frame)
        frame.Size = UDim2.new(1, 0, 0, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        Ui.padding(frame, 12, 16)
        Ui.list(frame, 8)
        return frame
    end
    local function caption(parent, text, order, color)
        return Kit.note(parent, text, 14, { TextColor3 = color or B.Soft, Size = UDim2.new(1, 0, 0, 18), TextWrapped = false, LayoutOrder = order })
    end

    -- Current rank -------------------------------------------------------------------------
    local current = stack(Kit.brightCard(scroll, B.Gold, { Name = "Current", LayoutOrder = 1 }))
    caption(current, K("rebirth.current"), 1, WHITE)
    local currentName = Kit.fitText(Kit.title(current, "", 28, { Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 2 }), 16)
    local currentBonus = Kit.note(current, "", 16, { LayoutOrder = 3 })

    -- Ladder -------------------------------------------------------------------------------
    local ladder = stack(Kit.panel(scroll, { Name = "Ladder", LayoutOrder = 2 }))
    Ui.text(ladder, K("rebirth.ladder"), 14, { Font = Enum.Font.GothamBold, TextColor3 = B.PanelSub, Size = UDim2.new(1, 0, 0, 18), TextWrapped = false, LayoutOrder = 1 })
    local ladderRows = {}
    for index, rank in Rebirth.Ranks do
        local row = Ui.new("Frame", {
            BackgroundColor3 = B.PanelSoft,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 46),
            LayoutOrder = index + 1,
            Parent = ladder,
        })
        Ui.corner(row, 10)
        local stroke = Ui.stroke(row, B.Ink, 2)
        local name = Ui.text(row, "", 16, {
            Font = Enum.Font.GothamBold,
            TextColor3 = B.PanelInk,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(0.5, -14, 1, 0),
            TextWrapped = false,
        })
        local info = Ui.text(row, "", 16, {
            Font = Kit.Font.Display,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 0),
            Size = UDim2.new(0.5, -14, 1, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = B.PanelInk,
            TextWrapped = false,
        })
        ladderRows[index] = { Frame = row, Stroke = stroke, Name = name, Info = info, Rank = rank }
    end

    -- Next rank ----------------------------------------------------------------------------
    local nextCard = stack(Kit.brightCard(scroll, B.Purple, { Name = "Next", LayoutOrder = 3 }))
    local nextTitle = Kit.fitText(Kit.title(nextCard, "", 22, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1 }), 14)
    local _, levelFill, levelValue = Kit.statBar(nextCard, K("rebirth.req_level"), "", 0, B.Yellow, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 38) })
    local _, moneyFill, moneyValue = Kit.statBar(nextCard, K("rebirth.req_money"), "", 0, B.Yellow, { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 38) })
    caption(nextCard, K("rebirth.resets"), 5)
    Kit.note(nextCard, K("rebirth.resets_list"), 15, { TextColor3 = BAD, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 6 })
    caption(nextCard, K("rebirth.keeps"), 7)
    Kit.note(nextCard, K("rebirth.keeps_list"), 15, { TextColor3 = GOOD, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 8 })
    local reasonText = Kit.note(nextCard, "", 15, { TextColor3 = B.Yellow, LayoutOrder = 9 })

    local remote = Remotes.getFunction("Rebirth")
    local busy, armedUntil = false, 0
    local render
    local button = Kit.chunky(nextCard, "", B.Green, function()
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
                Kit.success(current)
            else
                window.toast(result.reason, "bad")
            end
            render()
        end)
    end, { Name = "Promote", Size = UDim2.new(1, 0, 0, 56), TextSize = 22, LayoutOrder = 10 })

    -- Top rank reached ---------------------------------------------------------------------
    local topCard = stack(Kit.brightCard(scroll, B.Gold, { Name = "Top", LayoutOrder = 4 }))
    local topText = Kit.title(topCard, "", 19, { TextWrapped = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })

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
            entry.Frame.BackgroundColor3 = if here then B.Yellow elseif done then Color3.fromRGB(132, 214, 140) else B.PanelSoft
            entry.Stroke.Thickness = if here then 3 else 2
            entry.Stroke.Color = if here then B.Ink else Color3.fromRGB(96, 118, 170)
            entry.Name.Text = entry.Rank.Icon .. "  " .. rankName(entry.Rank)
            entry.Name.TextColor3 = if done then B.PanelSub else B.PanelInk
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
        levelValue.TextColor3 = if levelOk then GOOD else BAD
        levelFill.Size = UDim2.fromScale(math.clamp(level / Rebirth.RequiredLevel, 0, 1), 1)
        moneyValue.Text = Format.money(math.max(money, 0)) .. " / " .. Format.money(nextRank.Cost)
        moneyValue.TextColor3 = if moneyOk then GOOD else BAD
        moneyFill.Size = UDim2.fromScale(math.clamp(math.max(money, 0) / math.max(nextRank.Cost, 1), 0, 1), 1)

        local blockKey, blockArgs = Rebirth.blocker(level, money, count)
        reasonText.Text = if blockKey then L(blockKey, blockArgs) else ""
        reasonText.Visible = blockKey ~= nil
        local armed = os.clock() <= armedUntil
        button.Text = if busy then "..." elseif armed then L("rebirth.confirm") else L("rebirth.button", { rank = rankName(nextRank) })
        Kit.chunkyColor(button, if blockKey then Color3.fromRGB(104, 112, 140) elseif armed then B.Red else B.Green)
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
