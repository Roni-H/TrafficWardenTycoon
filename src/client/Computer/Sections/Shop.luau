--!nonstrict
--[[
    Upgrades (section Id "Shop": the HUD's Upgrades button and the tutorial open it by that id).
    The player's level and what opens next, then five tabs:
      Warden    player upgrades (Config.Upgrades, Group "Player")
      Building  how the office grows level by level (Client/HQ/HQExterior) and the building
                upgrades (Group "Building"), which also add to the office's look
      Style     uniforms, VIP clothes, trails and auras
      UI        colour themes for the whole interface
      Nametags  the animated tag in front of your name
      Pets      pets that follow you (a turning 3D preview) and give a small bonus
    Items with Exclusive come from the Store ("Store"), the Sky Runner climb ("Parkour") or
    redeem codes ("Code"); their button says where.
    Patrol cars and their looks are in the Cars section.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))
local Progression = require(Shared:WaitForChild("Progression"))
local Upgrades = require(Shared:WaitForChild("Upgrades"))
local Gear = require(Shared:WaitForChild("Gear"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))

local Client = script.Parent.Parent.Parent
local ClientState = require(Client:WaitForChild("Util"):WaitForChild("ClientState"))
local Nametag = require(Client:WaitForChild("Util"):WaitForChild("Nametag"))
local HQExterior = require(Client:WaitForChild("HQ"):WaitForChild("HQExterior"))
local PetPreview = require(Client:WaitForChild("Util"):WaitForChild("PetPreview"))

local L, K = Locale.get, Locale.token

local Section = { Id = "Shop", Name = K("section.Shop"), Icon = "\u{2B06}\u{FE0F}" }

local TABS = { "Player", "Building", "Style", "Ui", "Nametag", "Pet" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26) -- the window's title bar shows the name

    local levelCard = Ui.card(scroll, { LayoutOrder = 2 })
    local levelTitle = Ui.text(levelCard, "", 17, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 1 })
    local _, levelFill = Ui.bar(levelCard, 0, T.Accent, { Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 2 })
    local nextLabel = Ui.text(levelCard, "", 12, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
    })

    -- Tabs ------------------------------------------------------------------------------
    local tabBar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 3, Parent = scroll })
    Ui.list(tabBar, 8, Enum.FillDirection.Horizontal)
    local pages, tabButtons = {}, {}
    local currentTab = TABS[1]
    local function showTab(id)
        currentTab = id
        for tabId, tabPage in pages do
            tabPage.Visible = tabId == id
        end
        for tabId, button in tabButtons do
            local active = tabId == id
            button.BackgroundColor3 = if active then T.AmberBg else T.Tile
            button.TextColor3 = if active then T.Accent else T.SubText
        end
    end
    for index, id in TABS do
        tabButtons[id] = Ui.smallButton(tabBar, K("upgrades.tab." .. id), nil, function()
            showTab(id)
        end, { LayoutOrder = index, Name = "Tab_" .. id })
        local tabPage = Ui.new("Frame", {
            Name = "Page_" .. id,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 4,
            Visible = false,
            Parent = scroll,
        })
        Ui.list(tabPage, 14)
        pages[id] = tabPage
    end

    -- Building tab: the office card ----------------------------------------------------
    local officeCard = Ui.card(pages.Building, { LayoutOrder = 1 })
    Ui.text(officeCard, K("upgrades.office"), 12, { Font = Enum.Font.GothamBold, TextColor3 = T.Muted, LayoutOrder = 1 })
    local officeStage = Ui.text(officeCard, "", 17, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 2 })
    local _, officeFill = Ui.bar(officeCard, 0, T.Accent, { Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 3 })
    local officeNext = Ui.text(officeCard, "", 14, { TextColor3 = T.Green, Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 4 })
    Ui.text(officeCard, K("upgrades.office_desc"), 12, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 5,
    })

    -- Upgrade cards (both groups). Built once and only updated, so the page never jumps.
    local grids = {}
    Ui.sectionTitle(pages.Player, K("upgrades.player"), 1)
    grids.Player = Ui.grid(pages.Player, 3, 262, 14, { LayoutOrder = 2 })
    Ui.sectionTitle(pages.Building, K("upgrades.building"), 2)
    grids.Building = Ui.grid(pages.Building, 3, 262, 14, { LayoutOrder = 3 })
    local cards = {}
    -- every upgrade gets its own colour: icon badge, header glow, level bar
    local PALETTE = {
        Color3.fromRGB(62, 218, 134), Color3.fromRGB(90, 170, 255), Color3.fromRGB(180, 120, 255), Color3.fromRGB(255, 160, 60),
        Color3.fromRGB(255, 110, 170), Color3.fromRGB(60, 210, 230), Color3.fromRGB(255, 210, 60), Color3.fromRGB(255, 100, 90),
    }
    for index, id in Config.UpgradeOrder do
        local upgrade = Config.Upgrades[id]
        local color = PALETTE[(index - 1) % #PALETTE + 1]
        local grid = grids[upgrade.Group or "Player"] or grids.Player
        local frame = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = index, ClipsDescendants = true, Parent = grid })
        Ui.corner(frame, 18)
        local stroke = Ui.stroke(frame, color:Lerp(T.Card, 0.55), 2)
        -- glowing header
        local header = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 74), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = frame })
        Ui.corner(header, 18)
        Ui.new("UIGradient", {
            Color = ColorSequence.new(color:Lerp(T.Card, 0.55), T.Card),
            Rotation = 90,
            Parent = header,
        })
        local badge = Ui.new("Frame", { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(50, 50), BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.35), BorderSizePixel = 0, Parent = frame })
        Ui.corner(badge, 14)
        Ui.stroke(badge, color, 2)
        Ui.text(badge, upgrade.Icon, 26, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        Ui.fit(Ui.text(frame, K("upgrade." .. id .. ".name"), 18, { Position = UDim2.fromOffset(76, 14), Size = UDim2.new(1, -150, 0, 24), Font = Enum.Font.GothamBlack, TextWrapped = false }))
        local tier = Ui.text(frame, "", 13, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -14, 0, 16),
            Size = UDim2.fromOffset(64, 22),
            BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.55),
            BackgroundTransparency = 0,
            Font = Enum.Font.GothamBlack,
            TextColor3 = color,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        Ui.corner(tier, 11)
        Ui.fit(Ui.text(frame, K("upgrade." .. id .. ".desc"), 12, { Position = UDim2.fromOffset(76, 40), Size = UDim2.new(1, -90, 0, 32), TextColor3 = T.SubText }))
        -- level bar
        local barBack = Ui.new("Frame", { Position = UDim2.fromOffset(14, 84), Size = UDim2.new(1, -28, 0, 10), BackgroundColor3 = T.Tile, BorderSizePixel = 0, Parent = frame })
        Ui.corner(barBack, 5)
        local barFill = Ui.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = color, BorderSizePixel = 0, Parent = barBack })
        Ui.corner(barFill, 5)
        Ui.new("UIGradient", { Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.35)), Parent = barFill })
        -- now -> next
        local effects = Ui.new("Frame", { Position = UDim2.fromOffset(14, 104), Size = UDim2.new(1, -28, 0, 82), BackgroundColor3 = T.Tile, BorderSizePixel = 0, Parent = frame })
        Ui.corner(effects, 12)
        Ui.text(effects, K("shop.now"), 11, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(0.42, -12, 0, 14), Font = Enum.Font.GothamBold, TextColor3 = T.Muted, TextWrapped = false })
        local now = Ui.text(effects, "", 15, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(0.42, -12, 0, 46), Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
        Ui.text(effects, "\u{25B6}", 18, { Position = UDim2.new(0.42, 0, 0, 26), Size = UDim2.new(0.12, 0, 0, 30), TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        Ui.text(effects, K("shop.next"), 11, { Position = UDim2.new(0.56, 0, 0, 8), Size = UDim2.new(0.44, -12, 0, 14), Font = Enum.Font.GothamBold, TextColor3 = T.Muted, TextWrapped = false })
        local after = Ui.text(effects, "", 16, { Position = UDim2.new(0.56, 0, 0, 26), Size = UDim2.new(0.44, -12, 0, 46), Font = Enum.Font.GothamBlack, TextColor3 = T.Green })
        local button = Ui.button(frame, "", function()
            local result = ctx.action("buyUpgrade", { id = id })
            if result and result.ok then
                local pop = frame:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = frame })
                pop.Scale = 1.06
                game:GetService("TweenService"):Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
            end
        end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -14), Size = UDim2.new(1, -28, 0, 48), TextSize = 16 })
        button.Font = Enum.Font.GothamBlack
        cards[id] = { Stroke = stroke, Tier = tier, Now = now, After = after, Button = button, Fill = barFill, Color = color }
    end

    -- Gear cards (uniforms, trails, themes, nametags): buy once, then switch freely -------
    local gearCards = {}
    -- preview(frame, item) draws an optional picture above the button.
    local function gearGroup(parent, title, order, list, describe, preview, height)
        Ui.sectionTitle(parent, title, order)
        local gearGrid = Ui.grid(parent, 3, height or 200, 12, { LayoutOrder = order + 1 })
        for index, item in list do
            local frame = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = index, Parent = gearGrid })
            Ui.corner(frame, 16)
            local stroke = Ui.stroke(frame)
            Ui.padding(frame, 14)
            Ui.list(frame, 4)
            Ui.fit(Ui.text(frame, Locale.format("{icon}  {name}", { icon = item.Icon, name = K("gear." .. item.Id) }), 17, {
                Font = Enum.Font.GothamBold,
                TextWrapped = false,
                LayoutOrder = 1,
            }))
            if preview then
                preview(frame, item)
            end
            if describe then
                local label, value = describe(item)
                Ui.fit(Ui.text(frame, label, 13, { TextColor3 = T.SubText, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3 }))
                if value then
                    local stat = Ui.row(frame, value[1], value[2], { LayoutOrder = 4 })
                    stat.TextColor3 = T.Green
                end
            end
            local button = Ui.button(frame, "", function()
                local owned = ClientState.get("Owned") or {}
                if Gear.isOwned(owned, item.Id) then
                    ctx.action("equipGear", { id = item.Id })
                elseif item.Pass then
                    -- comes with a game pass: the Robux store
                    require(Client:WaitForChild("Util"):WaitForChild("UiBus")).call("OpenStore", "Passes")
                elseif item.Exclusive == "Store" then
                    require(Client:WaitForChild("Util"):WaitForChild("UiBus")).call("OpenStore", "Pets")
                elseif item.Exclusive == "Code" then
                    require(Client:WaitForChild("Util"):WaitForChild("UiBus")).call("OpenStore", "Codes")
                elseif item.Vip and Gear.VipGamePassId > 0 then
                    game:GetService("MarketplaceService"):PromptGamePassPurchase(game:GetService("Players").LocalPlayer, Gear.VipGamePassId)
                else
                    ctx.action("buyGear", { id = item.Id })
                end
            end, { LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 44), TextSize = 15 })
            gearCards[item.Id] = { Item = item, Stroke = stroke, Button = button }
        end
    end

    -- Style tab
    local normal, vip = {}, {}
    for _, uniform in Gear.Uniforms do
        table.insert(if uniform.Vip then vip else normal, uniform)
    end
    gearGroup(pages.Style, K("upgrades.uniforms"), 1, normal, function(uniform)
        local percent = math.round(uniform.XpBonus * 100)
        return K("gear.uniform_desc", { n = percent }), { K("gear.bonus"), "+" .. percent .. " %" }
    end)
    gearGroup(pages.Style, K("upgrades.vip"), 10, vip, function(uniform)
        local percent = math.round(uniform.XpBonus * 100)
        return K("gear.vip_desc", { n = percent }), { K("gear.bonus"), "+" .. percent .. " %" }
    end)
    gearGroup(pages.Style, K("upgrades.trails"), 20, Gear.Trails, nil, function(frame, item)
        local strip = Ui.new("Frame", { BackgroundColor3 = T.Tile, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 2, Parent = frame })
        Ui.corner(strip, 12)
        if item.Colors then
            local keys = {}
            for i, color in item.Colors do
                table.insert(keys, ColorSequenceKeypoint.new((i - 1) / math.max(#item.Colors - 1, 1), color))
            end
            local streak = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 12, 0.5, 0),
                Size = UDim2.new(1, -24, 0, 14),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                Parent = strip,
            })
            Ui.corner(streak, 7)
            Ui.new("UIGradient", {
                Color = ColorSequence.new(keys),
                Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.85) }),
                Parent = streak,
            })
        else
            Ui.text(strip, "\u{2014}", 18, { Size = UDim2.fromScale(1, 1), TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Center })
        end
        Ui.fit(Ui.text(frame, K("gear.trail_desc"), 12, { TextColor3 = T.SubText, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3 }))
    end)

    gearGroup(pages.Style, K("upgrades.auras"), 30, Gear.Auras, nil, function(frame, item)
        local strip = Ui.new("Frame", { BackgroundColor3 = Color3.fromRGB(8, 9, 13), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 2, Parent = frame })
        Ui.corner(strip, 12)
        if item.Colors then
            Ui.new("UIGradient", { Color = ColorSequence.new(item.Colors[1]:Lerp(Color3.new(0, 0, 0), 0.5), item.Colors[#item.Colors]:Lerp(Color3.new(0, 0, 0), 0.7)), Parent = strip })
        end
        Ui.text(strip, if item.None then "\u{2014}" else string.rep(item.Icon .. " ", 3), 22, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        Ui.fit(Ui.text(frame, K("gear.aura_desc"), 12, { TextColor3 = T.SubText, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3 }))
    end)

    -- Pets tab: a turning 3D pet, its tier and bonus
    Ui.text(pages.Pet, K("upgrades.pets_desc"), 13, { TextColor3 = T.SubText, LayoutOrder = 0 })
    gearGroup(pages.Pet, K("upgrades.pets"), 1, Gear.Pets, nil, function(frame, item)
        local tier = Gear.PetTiers[item.Tier or ""] or T.Muted
        local stage = Ui.new("Frame", { BackgroundColor3 = tier:Lerp(Color3.new(0, 0, 0), 0.65), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 96), LayoutOrder = 2, Parent = frame })
        Ui.corner(stage, 12)
        Ui.stroke(stage, tier:Lerp(T.Card, 0.3), 1.5)
        if item.None then
            Ui.text(stage, "\u{2014}", 22, { Size = UDim2.fromScale(1, 1), TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Center })
        else
            PetPreview.new(stage, item.Id)
            local badge = Ui.text(stage, Locale.upper(L("pet.tier." .. item.Tier)), 11, {
                Position = UDim2.fromOffset(8, 8),
                Size = UDim2.fromOffset(0, 18),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundTransparency = 0,
                BackgroundColor3 = tier:Lerp(Color3.new(0, 0, 0), 0.35),
                Font = Enum.Font.GothamBlack,
                TextColor3 = Color3.new(1, 1, 1),
                TextWrapped = false,
            })
            Ui.corner(badge, 9)
            Ui.padding(badge, 0, 8)
        end
        local text = if item.Bonus
            then K("pet.bonus", { n = math.floor(item.Bonus.Value * 100 + 0.5), stat = K("pet.stat." .. item.Bonus.Stat) })
            else K("pet.none_desc")
        local bonus = Ui.text(frame, text, 13, { TextColor3 = if item.Bonus then T.Green else T.SubText, Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3 })
        Ui.fit(bonus)
    end, 236)

    -- UI tab: colour swatches of each theme
    Ui.text(pages.Ui, K("upgrades.themes_desc"), 13, { TextColor3 = T.SubText, LayoutOrder = 0 })
    gearGroup(pages.Ui, K("upgrades.themes"), 1, Gear.Themes, nil, function(frame, item)
        local colors = item.Colors
        local preview = Ui.new("Frame", {
            BackgroundColor3 = colors.Background or T.Background,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 74),
            LayoutOrder = 2,
            Parent = frame,
        })
        Ui.corner(preview, 12)
        Ui.stroke(preview, colors.CardStroke or T.CardStroke)
        local mini = Ui.new("Frame", {
            Position = UDim2.fromOffset(10, 10),
            Size = UDim2.new(1, -20, 0, 30),
            BackgroundColor3 = colors.Card or Color3.fromRGB(22, 26, 35),
            BorderSizePixel = 0,
            Parent = preview,
        })
        Ui.corner(mini, 8)
        local pill = Ui.new("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -6, 0.5, 0),
            Size = UDim2.fromOffset(54, 18),
            BackgroundColor3 = colors.Accent or Color3.fromRGB(255, 196, 61),
            BorderSizePixel = 0,
            Parent = mini,
        })
        Ui.corner(pill, 9)
        Ui.new("Frame", { Position = UDim2.fromOffset(8, 9), Size = UDim2.new(0.4, 0, 0, 5), BackgroundColor3 = Color3.fromRGB(230, 232, 240), BorderSizePixel = 0, Parent = mini })
        for i, key in { "Tile", "Accent", "AccentDeep" } do
            local dot = Ui.new("Frame", {
                Position = UDim2.fromOffset(10 + (i - 1) * 26, 48),
                Size = UDim2.fromOffset(18, 18),
                BackgroundColor3 = colors[key] or T[key],
                BorderSizePixel = 0,
                Parent = preview,
            })
            Ui.corner(dot, 9)
        end
        Ui.fit(Ui.text(frame, K("gear.theme_desc"), 12, { TextColor3 = T.SubText, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 3 }))
    end, 214)

    -- Nametags tab: the real animated tag in front of the player's name
    Ui.text(pages.Nametag, K("upgrades.nametags_desc"), 13, { TextColor3 = T.SubText, LayoutOrder = 0 })
    local playerName = game:GetService("Players").LocalPlayer.DisplayName
    gearGroup(pages.Nametag, K("upgrades.nametags"), 1, Gear.Nametags, nil, function(frame, item)
        local stage = Ui.new("Frame", {
            BackgroundColor3 = Color3.fromRGB(8, 9, 13),
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 62),
            LayoutOrder = 2,
            ClipsDescendants = true,
            Parent = frame,
        })
        Ui.corner(stage, 12)
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = stage })
        local list = Ui.list(row, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center)
        list.VerticalAlignment = Enum.VerticalAlignment.Center
        local chip = Nametag.chip(row, item, 22)
        if chip then
            chip.LayoutOrder = 1
        end
        local name = Ui.text(row, playerName, 15, {
            Font = Enum.Font.GothamBlack,
            Size = UDim2.fromOffset(0, 24),
            AutomaticSize = Enum.AutomaticSize.X,
            TextWrapped = false,
            LayoutOrder = 2,
        })
        Ui.stroke(name, Color3.fromRGB(8, 8, 12), 1.2).ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
        Ui.fit(Ui.text(frame, if item.Effect and item.Effect ~= "None" then item.Effect .. (if item.Glow then " + Glow" else "") else K("gear.tag_desc"), 12, {
            TextColor3 = T.SubText,
            Size = UDim2.new(1, 0, 0, 18),
            LayoutOrder = 3,
        }))
    end, 196)

    local lastSnapshot
    local function paintGear(s)
        local owned = ClientState.get("Owned") or {}
        local equipped = ClientState.get("Equipped") or {}
        for id, card in gearCards do
            local item = card.Item
            local inUse = Gear.equippedIn(equipped, item.Slot)
            local isEquipped = inUse ~= nil and inUse.Id == id
            local has = Gear.isOwned(owned, id)
            local background, color = T.Tile, T.Muted
            if isEquipped then
                card.Button.Text = "\u{2713} " .. L("shop.in_use")
                color = T.Green
            elseif s.Level < (item.Level or 1) then
                card.Button.Text = "\u{1F512} " .. L("level.unlocks_at", { level = item.Level })
            elseif has then
                card.Button.Text = if item.Cost == 0 and not owned[id] then L("upgrades.use_free") else L("shop.use")
                background, color = T.BlueBg, T.Blue
            elseif item.Pass then
                card.Button.Text = "\u{1F6D2} " .. L("store." .. item.Pass .. ".name")
                background, color = Color3.fromRGB(70, 52, 10), Color3.fromRGB(255, 205, 60)
            elseif item.Exclusive then
                -- pets / auras / rewards that are never sold for money: where to get them
                card.Button.Text = L("shop.get_" .. string.lower(item.Exclusive))
                background, color = Color3.fromRGB(70, 52, 10), Color3.fromRGB(255, 205, 60)
            elseif item.Vip and Gear.VipGamePassId > 0 then
                card.Button.Text = "\u{2B50} " .. L("shop.vip_buy")
                background, color = Color3.fromRGB(70, 52, 10), Color3.fromRGB(255, 205, 60)
            else
                card.Button.Text = L("shop.buy") .. "  \u{b7}  " .. Format.money(item.Cost)
                if s.Balance >= item.Cost then
                    background, color = T.GreenBg, T.Green
                end
            end
            card.Button.BackgroundColor3 = background
            card.Button.TextColor3 = color
            card.Stroke.Color = if isEquipped then T.Green elseif item.Vip then Color3.fromRGB(255, 205, 60) else T.CardStroke
        end
    end

    local function paintOffice(level)
        local stage = HQLayout.stageFor(level)
        -- the small outside pieces and the tower milestones count together; at a level
        -- that has both the tower milestone is shown, it changes the building more
        local total = #HQExterior.Features + #HQCatalog.Tower
        local done, upcoming = 0, nil
        for _, list in { HQCatalog.Tower, HQExterior.Features } do
            for _, feature in list do
                if feature.Level <= level then
                    done += 1
                elseif not upcoming or feature.Level < upcoming.Level then
                    upcoming = feature
                end
            end
        end
        officeStage.Text = L("upgrades.office_stage", { stage = stage, max = #HQCatalog.Stages, floors = HQExterior.floorsFor(level), n = done, total = total })
        officeFill.Size = UDim2.fromScale(done / math.max(total, 1), 1)
        officeNext.Text = if upcoming
            then "\u{2728} " .. L("upgrades.office_next", { level = upcoming.Level, name = L("hq.ext." .. upcoming.Id) })
            else "\u{1F451} " .. L("upgrades.office_done")
    end
    showTab(currentTab)
    for _, key in { "Owned", "Equipped" } do
        ClientState.observe(key, function()
            if lastSnapshot then
                paintGear(lastSnapshot)
            end
        end)
    end

    return {
        onShow = function(args)
            if type(args) == "string" and pages[args] then
                showTab(args)
            end
        end,
        render = function(s)
            lastSnapshot = s
            paintGear(s)
            paintOffice(s.Level)
            local needed = Progression.xpForNext(s.Level)
            levelTitle.Text = if needed
                then string.format("%s  \u{b7}  %d / %d XP", L("level.n", { level = s.Level }), s.XP, needed)
                else L("level.n", { level = s.Level }) .. "  \u{b7}  " .. L("level.max")
            levelFill.Size = UDim2.fromScale(if needed then s.XP / needed else 1, 1)
            nextLabel.Text = if needed
                then L("shop.next_unlocks", { level = s.Level + 1, list = table.concat(Progression.unlocksAt(s.Level + 1), ", ") })
                else L("shop.all_unlocked")

            for id, card in cards do
                local upgrade = Config.Upgrades[id]
                local tier = s.Upgrades[id] or 0
                local cost = Upgrades.getCost(id, tier)
                local unlockLevel = Progression.upgradeUnlockLevel(id, tier)
                card.Tier.Text = tier .. " / " .. upgrade.MaxLevel
                card.Fill.Size = UDim2.fromScale(tier / math.max(upgrade.MaxLevel, 1), 1)
                card.Now.Text = if tier > 0 then Upgrades.effectText(id, tier) else "-"
                card.After.Text = if cost then Upgrades.effectText(id, tier + 1) else "\u{1F451} MAX"
                local background, color = T.Tile, T.Muted
                if not cost then
                    card.Button.Text = "\u{2713} " .. L("shop.maxed")
                    color = T.Green
                elseif s.Level < unlockLevel then
                    card.Button.Text = "\u{1F512} " .. L("level.unlocks_at", { level = unlockLevel })
                else
                    card.Button.Text = L("shop.buy") .. "  \u{b7}  " .. Format.money(cost)
                    if s.Balance >= cost then
                        background, color = T.GreenBg, T.Green
                    end
                end
                card.Button.BackgroundColor3 = background
                card.Button.TextColor3 = color
                card.Stroke.Color = if not cost then Color3.fromRGB(255, 205, 60) elseif color == T.Green then T.Green else card.Color:Lerp(T.Card, 0.55)
            end
        end,
    }
end

return Section
