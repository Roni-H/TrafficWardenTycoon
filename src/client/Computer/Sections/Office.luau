--!nonstrict
-- Office (the property tablet): a simple build shop. Pick a tab, tap BUILD on a card and the
-- item appears in a good free spot right away (HQLayout.autoSpot on the server). "Move"
-- opens build mode for anyone who wants to rearrange or sell. The Style tab holds the
-- floor plan and the colours.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent.Parent
local BuildController = require(Client:WaitForChild("Controllers"):WaitForChild("BuildController"))
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))

local L, K = Locale.get, Locale.token

local Section = { Id = "Office", Name = K("section.Office"), Icon = "\u{1F3E2}" }

local TABS = {
    { Id = "Work", Icon = "\u{1F5A5}\u{FE0F}", Color = Color3.fromRGB(70, 200, 120) },
    { Id = "Machine", Icon = "\u{2699}\u{FE0F}", Color = Color3.fromRGB(90, 160, 255) },
    { Id = "Furniture", Icon = "\u{1F6CB}\u{FE0F}", Color = Color3.fromRGB(80, 200, 220) },
    { Id = "Decor", Icon = "\u{1F33F}", Color = Color3.fromRGB(255, 170, 60) },
    { Id = "Yard", Icon = "\u{1F333}", Color = Color3.fromRGB(120, 210, 90) },
    { Id = "Style", Icon = "\u{1F3A8}", Color = Color3.fromRGB(220, 110, 255) },
}

function Section.build(page, ctx)
    local Ui = ctx.Ui
    local T = Ui.Theme

    -- Top bar: tabs on the left, building chip + Move on the right ---------------------
    local top = Ui.new("Frame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(16, 10),
        Size = UDim2.new(1, -32, 0, 56),
        BackgroundTransparency = 1,
        Parent = page,
    })
    local tabRow = Ui.new("Frame", { Size = UDim2.new(1, -250, 1, 0), BackgroundTransparency = 1, Parent = top })
    local tabList = Ui.list(tabRow, 8, Enum.FillDirection.Horizontal)
    tabList.VerticalAlignment = Enum.VerticalAlignment.Center

    local chip = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -118, 0.5, 0),
        Size = UDim2.fromOffset(124, 44),
        BackgroundColor3 = T.Tile,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = T.SubText,
        TextWrapped = true,
        Text = "",
        Parent = top,
    })
    Ui.corner(chip, 12)
    local moveButton = Ui.button(top, "\u{270B} " .. L("office.move"), function()
        ctx.close()
        BuildController.open()
    end, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(108, 44),
        BackgroundColor3 = T.BlueBg,
        TextColor3 = T.Blue,
        TextSize = 15,
    })
    moveButton.Name = "MoveButton"

    local body = Ui.new("Frame", {
        Name = "Body",
        Position = UDim2.fromOffset(0, 74),
        Size = UDim2.new(1, 0, 1, -74),
        BackgroundTransparency = 1,
        Parent = page,
    })

    local function send(action, args)
        local remote = Remotes.getFunction("HQAction")
        local ok, result = pcall(remote.InvokeServer, remote, action, args)
        if not ok or type(result) ~= "table" then
            ctx.toast(K("reason.connection"), "bad")
            return nil
        end
        if result.reason then
            ctx.toast(result.reason, if result.ok then "good" else "bad")
        end
        return result
    end

    -- Item pages ------------------------------------------------------------------------
    local pages = {}
    local cards = {}
    for _, tab in TABS do
        local scroll = Ui.scroll(body, { Visible = false })
        Ui.padding(scroll, 4, 16)
        pages[tab.Id] = scroll
    end

    for _, tab in TABS do
        if tab.Id ~= "Style" then
            local grid = Ui.grid(pages[tab.Id], 4, 212, 12, { LayoutOrder = 1 })
            local order = 0
            for _, itemId in HQCatalog.ItemOrder do
                local item = HQCatalog.Items[itemId]
                if item.Category == tab.Id then
                    order += 1
                    local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = order, Parent = grid })
                    Ui.corner(card, 18)
                    local stroke = Ui.stroke(card)
                    local badge = Ui.new("Frame", {
                        AnchorPoint = Vector2.new(0.5, 0),
                        Position = UDim2.new(0.5, 0, 0, 12),
                        Size = UDim2.fromOffset(64, 64),
                        BackgroundColor3 = tab.Color:Lerp(T.Card, 0.7),
                        BorderSizePixel = 0,
                        Parent = card,
                    })
                    Ui.corner(badge, 32)
                    Ui.text(badge, item.Icon, 34, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
                    local name = Ui.text(card, K("hq.item." .. itemId), 16, {
                        Position = UDim2.fromOffset(10, 82),
                        Size = UDim2.new(1, -20, 0, 22),
                        Font = Enum.Font.GothamBold,
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextWrapped = false,
                    })
                    Ui.fit(name)
                    local hasEffect = Locale.has("hq.effect." .. itemId)
                    local desc = Ui.text(card, if hasEffect then K("hq.effect." .. itemId) else "", 12, {
                        Position = UDim2.fromOffset(10, 106),
                        Size = UDim2.new(1, -20, 0, 32),
                        TextColor3 = T.Green,
                        TextXAlignment = Enum.TextXAlignment.Center,
                    })
                    Ui.fit(desc)
                    local count = Ui.text(card, "", 12, {
                        Position = UDim2.fromOffset(10, 140),
                        Size = UDim2.new(1, -20, 0, 14),
                        TextColor3 = T.Muted,
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextWrapped = false,
                    })
                    local button = Ui.button(card, "", function()
                        local result = send("autoPlace", { item = itemId })
                        if result and result.ok then
                            Sfx.play("Cash")
                            Sfx.play("Success")
                            ctx.toast(Locale.format("\u{2705} {name}", { name = K("hq.item." .. itemId) }), "good")
                        else
                            Sfx.play("Error")
                        end
                    end, {
                        AnchorPoint = Vector2.new(0.5, 1),
                        Position = UDim2.new(0.5, 0, 1, -10),
                        Size = UDim2.new(1, -20, 0, 44),
                        TextSize = 15,
                    })
                    cards[itemId] = { Stroke = stroke, Count = count, Button = button }
                end
            end
        end
    end

    -- Style page: floor plan + colours (the old office page, unchanged rules) -----------
    local styleScroll = pages.Style
    local buttons = {}
    local function optionGrid(title, order, options, key, prefix, onClick)
        Ui.sectionTitle(styleScroll, title, order)
        local grid = Ui.grid(styleScroll, 4, 48, 8, { LayoutOrder = order + 1 })
        for index, option in ipairs(options) do
            local button = Ui.button(grid, "", function()
                onClick(index)
            end, { TextSize = 15, LayoutOrder = index })
            if option.Color or option.GlassColor then
                local swatch = Ui.new("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 10, 0.5, 0),
                    Size = UDim2.fromOffset(20, 20),
                    BackgroundColor3 = option.Color or option.GlassColor,
                    BorderSizePixel = 0,
                    Parent = button,
                })
                Ui.corner(swatch, 6)
            end
            table.insert(buttons, { Button = button, Key = key, Index = index, Option = option, Text = prefix .. option.Id })
        end
    end
    optionGrid(K("office.layout"), 10, HQCatalog.Layouts, nil, "hq.layout.", function(index)
        send("setLayout", { layout = index })
    end)
    for order, key in HQCatalog.StyleOrder do
        optionGrid(K("hq.style." .. key), 10 + order * 2, HQCatalog.Styles[key], key, "hq.look.", function(index)
            send("setStyle", { key = key, value = index })
        end)
    end

    -- Tabs ------------------------------------------------------------------------------
    local tabButtons = {}
    local current = "Work"
    local function selectTab(id)
        current = id
        for _, tab in TABS do
            local active = tab.Id == id
            pages[tab.Id].Visible = active
            local entry = tabButtons[tab.Id]
            entry.Button.BackgroundColor3 = if active then tab.Color else T.Tile
            entry.Button.TextColor3 = if active then Color3.fromRGB(18, 20, 26) else T.Text
        end
    end
    for index, tab in TABS do
        local button = Ui.button(tabRow, Locale.format("{icon}  {name}", { icon = tab.Icon, name = K("office.tab." .. tab.Id) }), function()
            Sfx.play("Click")
            selectTab(tab.Id)
        end, { Size = UDim2.fromOffset(88, 48), TextSize = 13, LayoutOrder = index })
        button.Name = "Tab_" .. tab.Id
        tabButtons[tab.Id] = { Button = button }
    end
    selectTab(current)

    -- Refresh ---------------------------------------------------------------------------
    local function refresh()
        local view = ClientState.get("HQView")
        local company = ClientState.get("Company")
        local hq, level = ClientState.get("HQ"), (view and view.Level) or ClientState.get("Level")
        -- a co-owner spends the shared company's money
        local money = if view and view.Shared and company and company.Balance then company.Balance else (ClientState.get("Money") or 0)
        if not hq or not level then
            return
        end
        local stage = HQLayout.stageFor(level)
        local nextStage = HQCatalog.Stages[stage + 1]
        chip.Text = L("office.chip", { stage = stage, max = #HQCatalog.Stages })
            .. (if nextStage then "\n" .. L("office.chip_next", { level = nextStage.UnlockLevel }) else "")

        for itemId, card in cards do
            local item = HQCatalog.Items[itemId]
            local owned = HQLayout.count(hq, itemId)
            local max = HQLayout.maxCount(itemId, level)
            local cost = HQLayout.cost(itemId, owned)
            card.Count.Text = L("office.owned", { n = owned, max = max })
            local background, color, stroke = T.Tile, T.Muted, T.CardStroke
            if level < item.UnlockLevel then
                card.Button.Text = "\u{1F512} " .. L("level.n", { level = item.UnlockLevel })
            elseif owned >= max then
                card.Button.Text = if max == 0 then L("office.need_level") else "\u{2713} " .. L("office.maxed")
                color = if max == 0 then T.Muted else T.Green
            elseif cost == 0 then
                card.Button.Text = "\u{1F528} " .. L("office.build_free")
                background, color, stroke = T.GreenBg, T.Green, T.Green
            else
                card.Button.Text = "\u{1F528} " .. L("office.build") .. "  " .. Format.money(cost)
                if money >= cost then
                    background, color, stroke = T.GreenBg, T.Green, T.Green
                end
            end
            card.Button.BackgroundColor3 = background
            card.Button.TextColor3 = color
            card.Stroke.Color = stroke
        end

        for _, entry in buttons do
            local value = if entry.Key then hq.Style[entry.Key] or 1 else hq.Layout
            local locked = level < entry.Option.UnlockLevel
            local active = value == entry.Index
            entry.Button.Text = if locked then "\u{1F512} " .. L("level.n", { level = entry.Option.UnlockLevel }) else L(entry.Text)
            entry.Button.BackgroundColor3 = if active then T.GreenBg else T.Tile
            entry.Button.TextColor3 = if active then T.Green elseif locked then T.Muted else T.Text
        end
    end
    for _, key in { "HQ", "HQView", "Level", "Money", "Company" } do
        ClientState.observe(key, refresh)
    end

    return { render = refresh }
end

return Section
