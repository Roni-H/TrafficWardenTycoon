--!nonstrict
--[[
    StoreController - the Robux store window (Util/Window): game passes, cash packs and
    boosts from Shared/Monetization. Buying asks the server (StoreBuy), which opens Roblox's
    purchase prompt; in Studio, items without a real id are granted for free to test.
    UiBus: "ToggleStore", "OpenStore" (tab id), state "StoreOpen".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Gear = require(Shared:WaitForChild("Gear"))
local Locale = require(Shared:WaitForChild("Locale"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Nametag = require(Util:WaitForChild("Nametag"))
local UiBus = require(Util:WaitForChild("UiBus"))
local Window = require(Util:WaitForChild("Window"))

local L, K = Locale.get, Locale.token

local TABS = { "Passes", "Cash", "Boosts" }
local GOLD = Color3.fromRGB(255, 205, 60)

local StoreController = {}

local function minutesText(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function StoreController.start()
    local T = Ui.Theme
    local player = Players.LocalPlayer
    local window = Window.new({
        Name = "StoreMenu",
        Title = K("store.title"),
        Subtitle = K("store.subtitle"),
        Icon = "\u{1F6D2}",
        Accent = GOLD,
        Size = Vector2.new(1040, 720),
        OpenKey = "StoreOpen",
    })
    local scroll = Ui.scroll(window.Content)
    Ui.padding(scroll, 20, 24)

    local testBanner = Ui.alert(scroll, K("store.test_mode"), "warn", { LayoutOrder = 0, Visible = false })
    local tabBar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 1, Parent = scroll })
    Ui.list(tabBar, 8, Enum.FillDirection.Horizontal)
    local pages, tabButtons = {}, {}
    local function showTab(id)
        for tabId, page in pages do
            page.Visible = tabId == id
        end
        for tabId, button in tabButtons do
            local active = tabId == id
            button.BackgroundColor3 = if active then T.AmberBg else T.Tile
            button.TextColor3 = if active then GOLD else T.SubText
        end
    end
    for index, id in TABS do
        tabButtons[id] = Ui.smallButton(tabBar, K("store.tab." .. id), nil, function()
            showTab(id)
        end, { LayoutOrder = index })
        local page = Ui.grid(scroll, 3, if id == "Passes" then 300 else 250, 14, { LayoutOrder = 2, Visible = false })
        pages[id] = page
    end

    local buyRemote = Remotes.getFunction("StoreBuy")
    local busy = false
    local function buy(id)
        if busy then
            return
        end
        busy = true
        task.spawn(function()
            local ok, result = pcall(buyRemote.InvokeServer, buyRemote, id)
            busy = false
            if not ok or type(result) ~= "table" then
                window.toast(K("reason.connection"), "bad")
            elseif result.reason then
                window.toast(result.reason, if result.ok then "good" else "bad")
            end
        end)
    end

    local cards = {} -- [id] = { Item, Button, Stroke, Extra? }
    local function card(page, item, order)
        local color = item.Color or GOLD
        local frame = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = order, Parent = page })
        Ui.corner(frame, 18)
        local stroke = Ui.stroke(frame, color:Lerp(T.Card, 0.5), 2)
        Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 210)), Parent = frame })
        Ui.padding(frame, 14)
        Ui.list(frame, 6, nil, Enum.HorizontalAlignment.Center)
        if item.Tag then
            Ui.badge(frame, L("store.tag." .. item.Tag), "warn", { LayoutOrder = 0 })
        end
        Ui.chip(frame, item.Icon, 58, color:Lerp(T.Card, 0.7), { LayoutOrder = 1 })
        Ui.fit(Ui.text(frame, K("store." .. item.Id .. ".name"), 18, {
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            LayoutOrder = 2,
        }))
        local desc = Ui.text(frame, K("store." .. item.Id .. ".desc"), 12, {
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.new(1, 0, 0, if item.IsPass then 62 else 34),
            LayoutOrder = 3,
        })
        local extra = nil
        if item.Money and not item.IsPass then -- (a pass's Money is a multiplier, not cash)
            extra = Ui.text(frame, "", 22, { Font = Enum.Font.GothamBlack, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 4 })
        elseif item.Kind == "Money" or item.Kind == "Luck" then
            extra = Ui.text(frame, "", 13, { Font = Enum.Font.GothamBold, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 4 })
        elseif item.Id == "VIP" or item.Id == "TycoonStyle" then
            -- the tag that comes with it, live
            local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 4, Parent = frame })
            local list = Ui.list(row, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center)
            list.VerticalAlignment = Enum.VerticalAlignment.Center
            Nametag.chip(row, Gear.byId[if item.Id == "VIP" then "TagVip" else "TagTycoon"], 22)
        end
        local button = Ui.button(frame, "", function()
            buy(item.Id)
        end, { LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 46), TextSize = 17 })
        cards[item.Id] = { Item = item, Button = button, Stroke = stroke, Extra = extra, Desc = desc }
    end
    for index, item in Monetization.Passes do
        card(pages.Passes, item, index)
    end
    for index, item in Monetization.Cash do
        card(pages.Cash, item, index)
    end
    for index, item in Monetization.Boosts do
        card(pages.Boosts, item, index)
    end

    local function render()
        local store = ClientState.get("Store") or {}
        local passes = store.Passes or {}
        local level = ClientState.get("Level") or 1
        testBanner.Visible = store.TestMode == true
        for id, entry in cards do
            local item = entry.Item
            local owned = item.IsPass and passes[id] == true
            entry.Button.Text = if owned then "\u{2713} " .. L("store.owned_short") else "R$ " .. item.Robux
            entry.Button.BackgroundColor3 = if owned then T.Tile else T.GreenBg
            entry.Button.TextColor3 = if owned then T.Green else T.Green
            entry.Stroke.Color = if owned then T.Green else (item.Color or GOLD):Lerp(T.Card, 0.5)
            if entry.Extra then
                if item.Money and not item.IsPass then
                    entry.Extra.Text = "+" .. Format.money(Monetization.cashFor(item, level))
                elseif item.Kind == "Money" then
                    local left = player:GetAttribute("MoneyBoostSeconds")
                    entry.Extra.Text = if left and left > 0 then L("store.active", { x = player:GetAttribute("MoneyBoost") or item.Multiplier, time = minutesText(left) }) else L("store.boost_info", { x = item.Multiplier, n = item.Minutes })
                elseif item.Kind == "Luck" then
                    local left = store.LuckSeconds or 0
                    entry.Extra.Text = if left > 0 then L("store.active", { x = store.LuckMultiplier or item.Multiplier, time = minutesText(left) }) else L("store.boost_info", { x = item.Multiplier, n = item.Minutes })
                end
            end
        end
    end
    for _, key in { "Store", "Level" } do
        ClientState.observe(key, render)
    end
    Locale.Changed:Connect(render)
    window.Opened:Connect(render)
    task.spawn(function()
        while true do
            task.wait(1)
            if window.isOpen() then
                render()
            end
        end
    end)
    showTab("Passes")

    UiBus.register("ToggleStore", window.toggle)
    UiBus.register("OpenStore", function(tab)
        window.open()
        if tab and pages[tab] then
            showTab(tab)
        end
    end)
end

return StoreController
