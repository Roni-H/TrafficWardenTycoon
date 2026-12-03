--!nonstrict
-- Office (the property tablet): a simple build shop. Pick a tab, tap BUILD on a card and the
-- item appears in a good free spot right away (HQLayout.autoSpot on the server). The big
-- EDIT & MOVE button under the tabs opens build mode, where everything can be moved, turned
-- or sold. The Style tab holds the floor plan and the colours.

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
    local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))

    -- Top: the tabs in a row of their own (each an equal share, so none is cut off), and
    -- under them the big EDIT & MOVE button with the building chip beside it ----------
    local TAB_HEIGHT, EDIT_HEIGHT, TOP_GAP = 48, 62, 10
    local top = Ui.new("Frame", {
        Name = "Tabs",
        Position = UDim2.fromOffset(16, 10),
        Size = UDim2.new(1, -32, 0, TAB_HEIGHT),
        BackgroundTransparency = 1,
        Parent = page,
    })
    local tabRow = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = top })
    local tabList = Ui.list(tabRow, 8, Enum.FillDirection.Horizontal)
    tabList.VerticalAlignment = Enum.VerticalAlignment.Center

    -- bright shop look (Computer/ShopKit "Bright theme")
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    local GOOD = Color3.fromRGB(196, 255, 150)

    local editRow = Ui.new("Frame", {
        Name = "EditRow",
        Position = UDim2.fromOffset(16, 10 + TAB_HEIGHT + TOP_GAP),
        Size = UDim2.new(1, -32, 0, EDIT_HEIGHT),
        BackgroundTransparency = 1,
        Parent = page,
    })
    -- Edit & move: build mode, where everything in the office can be moved, turned or sold.
    -- Big, with a line saying so, because players did not find it as a small "Move".
    local edit = Kit.chunky(editRow, "", B.Purple, function()
        ctx.close()
        BuildController.open()
    end, {
        Name = "MoveButton",
        Size = UDim2.new(1, -196, 1, 0),
    })
    Ui.text(edit, "\u{270B}", 34, {
        Name = "Icon",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 4, 0.5, 0),
        Size = UDim2.fromOffset(44, 44),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 3,
    })
    Kit.fitText(Kit.title(edit, K("office.edit_title"), 22, {
        Name = "Title",
        Position = UDim2.fromOffset(58, 6),
        Size = UDim2.new(1, -64, 0, 26),
        ZIndex = 3,
    }), 12)
    Kit.fitText(Ui.text(edit, K("office.edit_desc"), 14, {
        Name = "Description",
        Position = UDim2.fromOffset(58, 33),
        Size = UDim2.new(1, -64, 0, 18),
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.fromRGB(236, 226, 255),
        TextWrapped = false,
        ZIndex = 3,
    }), 9)
    local chip = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 184, 1, 0),
        BackgroundColor3 = B.Panel,
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        TextColor3 = B.PanelInk,
        TextWrapped = true,
        Text = "",
        Parent = editRow,
    })
    Ui.corner(chip, 12)
    Ui.stroke(chip, B.Ink, 2.5)

    local bodyTop = 10 + TAB_HEIGHT + TOP_GAP + EDIT_HEIGHT + TOP_GAP
    local body = Ui.new("Frame", {
        Name = "Body",
        Position = UDim2.fromOffset(0, bodyTop),
        Size = UDim2.new(1, 0, 1, -bodyTop),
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
            local grid = Ui.grid(pages[tab.Id], 4, 238, 12, { LayoutOrder = 1 })
            local order = 0
            for _, itemId in HQCatalog.ItemOrder do
                local item = HQCatalog.Items[itemId]
                if item.Category == tab.Id then
                    order += 1
                    local card, stroke = Kit.card(grid, tab.Color, { LayoutOrder = order, Name = "Item_" .. itemId })
                    Kit.sunburst(card, { Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.fromOffset(210, 210), SizeConstraint = Enum.SizeConstraint.RelativeXY, Strength = 0.26 })
                    Kit.iconFrame(card, item.Icon, 64, tab.Color, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12) })
                    Kit.fitText(Kit.title(card, K("hq.item." .. itemId), 18, {
                        Position = UDim2.fromOffset(8, 80),
                        Size = UDim2.new(1, -16, 0, 24),
                        TextXAlignment = Enum.TextXAlignment.Center,
                    }), 12)
                    local hasEffect = Locale.has("hq.effect." .. itemId)
                    Kit.fitText(Kit.note(card, if hasEffect then K("hq.effect." .. itemId) else "", 15, {
                        Position = UDim2.fromOffset(8, 106),
                        Size = UDim2.new(1, -16, 0, 36),
                        TextColor3 = Color3.fromRGB(255, 246, 170),
                        TextXAlignment = Enum.TextXAlignment.Center,
                    }), 12)
                    local count = Kit.note(card, "", 15, {
                        Position = UDim2.fromOffset(8, 146),
                        Size = UDim2.new(1, -16, 0, 20),
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextWrapped = false,
                    })
                    local button = Kit.priceButton(card, function()
                        local result = send("autoPlace", { item = itemId })
                        if result and result.ok then
                            Kit.success(card, true)
                            Sfx.play("Cash")
                            Sfx.play("Success")
                            ctx.toast(Locale.format("\u{2705} {name}", { name = K("hq.item." .. itemId) }), "good")
                        else
                            Sfx.play("Error")
                        end
                    end, {
                        AnchorPoint = Vector2.new(0.5, 1),
                        Position = UDim2.new(0.5, 0, 1, -10),
                        Size = UDim2.new(1, -20, 0, 50),
                        TextSize = 20,
                    })
                    cards[itemId] = { Stroke = stroke, Count = count, Button = button, Color = tab.Color }
                end
            end
        end
    end

    -- Style page: floor plan + colours (the old office page, unchanged rules) -----------
    local styleScroll = pages.Style
    local buttons = {}
    local function optionGrid(title, order, options, key, prefix, onClick)
        Kit.title(styleScroll, title, 18, { Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order })
        local grid = Ui.grid(styleScroll, 4, 50, 10, { LayoutOrder = order + 1 })
        for index, option in ipairs(options) do
            local button = Kit.chunky(grid, "", B.Blue, function()
                onClick(index)
            end, { TextSize = 16, LayoutOrder = index })
            if option.Color or option.GlassColor then
                local swatch = Ui.new("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 10, 0.5, 0),
                    Size = UDim2.fromOffset(22, 22),
                    BackgroundColor3 = option.Color or option.GlassColor,
                    BorderSizePixel = 0,
                    Parent = button,
                })
                Ui.corner(swatch, 6)
                Ui.stroke(swatch, B.Ink, 2)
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
            -- the chosen tab is bright with a white edge (attribute Selected: the tutorial reads it)
            local color = Kit.vivid(tab.Color)
            Kit.chunkyColor(entry.Button, if active then color else color:Lerp(B.Ink, 0.48))
            entry.Button.Edge.PriceStroke.Color = if active then WHITE else B.Ink
            entry.Button:SetAttribute("Selected", active)
        end
    end
    for index, tab in TABS do
        local button = Kit.chunky(tabRow, Locale.format("{icon}  {name}", { icon = tab.Icon, name = K("office.tab." .. tab.Id) }), tab.Color, function()
            selectTab(tab.Id)
        end, { Name = "Tab_" .. tab.Id, Size = UDim2.new(1 / #TABS, -8 * (#TABS - 1) / #TABS, 0, TAB_HEIGHT), TextSize = 16, LayoutOrder = index })
        -- one line: a long name shrinks instead of wrapping under its icon
        button.TextWrapped = false
        button:FindFirstChildOfClass("UIPadding").PaddingLeft = UDim.new(0, 4)
        button:FindFirstChildOfClass("UIPadding").PaddingRight = UDim.new(0, 4)
        button.Edge.Position = UDim2.fromOffset(-4, 0)
        button.Edge.Size = UDim2.new(1, 8, 1, 0)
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
            -- Kit price states; "buy" sets the attribute TutorialBuy (the tutorial's spotlight looks for it)
            local stroke = B.Ink
            if level < item.UnlockLevel then
                Kit.setPrice(card.Button, "locked", "\u{1F512} " .. L("level.n", { level = item.UnlockLevel }))
            elseif owned >= max then
                if max == 0 then
                    Kit.setPrice(card.Button, "locked", L("office.need_level"))
                else
                    Kit.setPrice(card.Button, "equipped", "\u{2713} " .. L("office.maxed"))
                end
            elseif cost == 0 then
                Kit.setPrice(card.Button, "buy", "\u{1F528} " .. L("office.build_free"))
                stroke = WHITE
            elseif money >= cost then
                Kit.setPrice(card.Button, "buy", "\u{1F528} " .. L("office.build") .. "  " .. Format.money(cost))
                stroke = WHITE
            else
                Kit.setPrice(card.Button, "need", "\u{1F528} " .. L("office.build") .. "  " .. Format.money(cost), money / math.max(cost, 1))
            end
            card.Stroke.Color = stroke
        end

        for _, entry in buttons do
            local value = if entry.Key then hq.Style[entry.Key] or 1 else hq.Layout
            local locked = level < entry.Option.UnlockLevel
            local active = value == entry.Index
            entry.Button.Text = if locked then "\u{1F512} " .. L("level.n", { level = entry.Option.UnlockLevel }) else L(entry.Text)
            Kit.chunkyColor(entry.Button, if active then B.Green elseif locked then Color3.fromRGB(92, 98, 122) else B.Blue)
            entry.Button.Edge.PriceStroke.Color = if active then WHITE else B.Ink
        end
    end
    for _, key in { "HQ", "HQView", "Level", "Money", "Company" } do
        ClientState.observe(key, refresh)
    end

    return { render = refresh }
end

return Section
