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
local CosmeticArt = require(Client:WaitForChild("Util"):WaitForChild("CosmeticArt")) -- drawn previews of the looks

local L, K = Locale.get, Locale.token

local Section = { Id = "Shop", Name = K("section.Shop"), Icon = "\u{2B06}\u{FE0F}" }

local TABS = { "Player", "Building", "Style", "Ui", "Nametag", "Pet" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local T = Ui.Theme
    local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit")) -- tabs, item cards, the price button
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26) -- the window's title bar shows the name

    -- bright shop look (Computer/ShopKit "Bright theme")
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    local GOOD = Color3.fromRGB(196, 255, 150) -- a gain, on a coloured card
    local function infoPanel(parent, order)
        local panel = Kit.panel(parent, { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
        Ui.padding(panel, 12, 16)
        Ui.list(panel, 6)
        return panel
    end
    local levelCard = infoPanel(scroll, 2)
    local levelTitle = Ui.text(levelCard, "", 20, { Font = Kit.Font.Display, TextColor3 = B.PanelInk, Size = UDim2.new(1, 0, 0, 26), TextWrapped = false, LayoutOrder = 1 })
    local _, levelFill = Kit.meter(levelCard, 0, B.Orange, { LayoutOrder = 2 })
    local nextLabel = Ui.text(levelCard, "", 15, {
        Font = Enum.Font.GothamBold,
        TextColor3 = B.PanelSub,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
    })

    -- Tabs ------------------------------------------------------------------------------
    local pages, tabOf = {}, {}
    local currentTab = TABS[1]
    local tabs = Kit.tabs(scroll, {
        Ids = TABS,
        Accent = Color3.fromRGB(62, 218, 134),
        Order = 3,
        Text = function(id)
            return K("upgrades.tab." .. id)
        end,
        OnSelect = function(id)
            currentTab = id
            for tabId, tabPage in pages do
                tabPage.Visible = tabId == id
            end
            Kit.slideIn(pages[id])
        end,
    })
    local function showTab(id)
        tabs.select(id)
    end
    for _, id in TABS do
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
        tabOf[tabPage] = id
    end
    -- which tabs have something to buy right now (the "!" dot on the tab)
    local gearAffordable, upgradeAffordable = {}, {}
    local function paintBadges()
        for _, id in TABS do
            tabs.setBadge(id, gearAffordable[id] == true or upgradeAffordable[id] == true)
        end
    end

    -- Building tab: the office card ----------------------------------------------------
    local officeCard = infoPanel(pages.Building, 1)
    Ui.text(officeCard, K("upgrades.office"), 14, { Font = Enum.Font.GothamBold, TextColor3 = B.PanelSub, LayoutOrder = 1 })
    local officeStage = Ui.fit(Ui.text(officeCard, "", 19, { Font = Kit.Font.Display, TextColor3 = B.PanelInk, TextWrapped = false, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 2 }))
    local _, officeFill = Kit.meter(officeCard, 0, B.Orange, { LayoutOrder = 3 })
    local officeNext = Ui.text(officeCard, "", 15, { TextColor3 = B.GreenDeep, Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 4 })
    Ui.text(officeCard, K("upgrades.office_desc"), 15, {
        Font = Enum.Font.GothamBold,
        TextColor3 = B.PanelSub,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 5,
    })

    -- Upgrade cards (both groups). Built once and only updated, so the page never jumps.
    local grids = {}
    local function groupTitle(parent, text, order)
        return Kit.title(parent, text, 19, { Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order })
    end
    groupTitle(pages.Player, K("upgrades.player"), 1)
    grids.Player = Ui.grid(pages.Player, 3, 258, 14, { LayoutOrder = 2 })
    groupTitle(pages.Building, K("upgrades.building"), 2)
    grids.Building = Ui.grid(pages.Building, 3, 258, 14, { LayoutOrder = 3 })
    local cards = {}
    -- every upgrade gets its own bright card colour
    for index, id in Config.UpgradeOrder do
        local upgrade = Config.Upgrades[id]
        local color = Kit.CardColors[(index - 1) % #Kit.CardColors + 1]
        local grid = grids[upgrade.Group or "Player"] or grids.Player
        local frame, stroke = Kit.brightCard(grid, color, { LayoutOrder = index, Name = "Upgrade_" .. id })
        Kit.sunburst(frame, { Position = UDim2.fromOffset(39, 39), Size = UDim2.fromOffset(200, 200), SizeConstraint = Enum.SizeConstraint.RelativeXY, Strength = 0.24 })
        Kit.iconFrame(frame, upgrade.Icon, 54, color, { Position = UDim2.fromOffset(12, 12) })
        Kit.fitText(Kit.title(frame, K("upgrade." .. id .. ".name"), 20, { Position = UDim2.fromOffset(76, 8), Size = UDim2.new(1, -152, 0, 26) }), 13)
        local tier = Kit.title(frame, "", 14, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -10, 0, 10),
            Size = UDim2.fromOffset(62, 24),
            BackgroundColor3 = B.Ink,
            BackgroundTransparency = 0.35,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        Ui.corner(tier, 8)
        Kit.fitText(Kit.note(frame, K("upgrade." .. id .. ".desc"), 15, { Position = UDim2.fromOffset(76, 36), Size = UDim2.new(1, -86, 0, 38), TextYAlignment = Enum.TextYAlignment.Top }), 12)
        local _, barFill = Kit.meter(frame, 0, B.Yellow, { Position = UDim2.fromOffset(12, 82), Size = UDim2.new(1, -24, 0, 13) })
        -- now > next
        local effects = Ui.new("Frame", { Name = "Effects", Position = UDim2.fromOffset(12, 104), Size = UDim2.new(1, -24, 0, 76), BackgroundColor3 = B.Ink, BackgroundTransparency = 0.7, BorderSizePixel = 0, Parent = frame })
        Ui.corner(effects, 12)
        Kit.note(effects, K("shop.now"), 14, { Position = UDim2.fromOffset(10, 5), Size = UDim2.new(0.42, -10, 0, 18), TextWrapped = false, TextColor3 = B.Soft })
        local now = Kit.fitText(Kit.title(effects, "", 17, { Position = UDim2.fromOffset(10, 24), Size = UDim2.new(0.42, -10, 0, 46), TextWrapped = true }), 12)
        Kit.title(effects, ">", 26, { Position = UDim2.new(0.42, 0, 0, 24), Size = UDim2.new(0.12, 0, 0, 44), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = B.Yellow })
        Kit.note(effects, K("shop.next"), 14, { Position = UDim2.new(0.56, 0, 0, 5), Size = UDim2.new(0.44, -10, 0, 18), TextWrapped = false, TextColor3 = B.Soft })
        local after = Kit.fitText(Kit.title(effects, "", 18, { Position = UDim2.new(0.56, 0, 0, 24), Size = UDim2.new(0.44, -10, 0, 46), TextColor3 = GOOD, TextWrapped = true }), 12)
        local button = Kit.priceButton(frame, function()
            local result = ctx.action("buyUpgrade", { id = id })
            if result and result.ok then
                Kit.success(frame)
            end
        end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.new(1, -24, 0, 50), TextSize = 22 })
        cards[id] = { Stroke = stroke, Tier = tier, Now = now, After = after, Button = button, Fill = barFill, Color = color, Tab = if grid == grids.Building then "Building" else "Player" }
    end

    -- Gear cards (uniforms, trails, themes, nametags): buy once, then switch freely -------
    local gearCards = {}
    -- frame colour of a gear card: pets by their tier, the rest by how late they unlock;
    -- anything that is not sold for money is gold
    local function gearColor(item)
        if item.Tier and Gear.PetTiers[item.Tier] then
            return Gear.PetTiers[item.Tier]
        elseif item.Vip or item.Pass or item.Exclusive then
            return Kit.rarity("Legendary").Color
        end
        local level = item.Level or 1
        return Kit.rarity(if level >= 45 then "Mythic" elseif level >= 32 then "Legendary" elseif level >= 20 then "UltraRare" elseif level >= 8 then "Rare" else "Common").Color
    end
    -- preview(frame, item) draws an optional picture above the button.
    local function gearGroup(parent, title, order, list, describe, preview, height)
        groupTitle(parent, title, order)
        local gearGrid = Ui.grid(parent, 3, (height or 204) + 8, 12, { LayoutOrder = order + 1 })
        for index, item in list do
            local color = gearColor(item)
            local frame, stroke = Kit.card(gearGrid, color, { LayoutOrder = index, Name = "Gear_" .. item.Id })
            Ui.padding(frame, 12)
            Ui.list(frame, 6)
            local head = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 1, Parent = frame })
            Kit.iconFrame(head, item.Icon, 38, color)
            Kit.fitText(Kit.title(head, K("gear." .. item.Id), 19, { Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -48, 1, 0) }), 12)
            if preview then
                preview(frame, item)
            end
            if describe then
                local label, value = describe(item)
                Kit.fitText(Kit.note(frame, label, 15, { Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 3 }), 12)
                if value then
                    local stat = Ui.row(frame, value[1], value[2], { LayoutOrder = 4 })
                    stat.TextColor3 = GOOD
                    stat.TextSize = 15
                    Kit.textInk(stat, 1.2)
                    local statLabel = stat.Parent:FindFirstChild("Label")
                    if statLabel then
                        statLabel.TextColor3 = WHITE
                        statLabel.Font = Enum.Font.GothamBold
                        Kit.textInk(statLabel, 1.2)
                    end
                end
            end
            local button = Kit.priceButton(frame, function()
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
                    local result = ctx.action("buyGear", { id = item.Id })
                    if result and result.ok then
                        Kit.success(frame)
                    end
                end
            end, { LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 48), TextSize = 20 })
            gearCards[item.Id] = { Item = item, Stroke = stroke, Button = button, Color = color, Tab = tabOf[parent] }
        end
    end

    -- Style tab
    local normal, vip = {}, {}
    for _, uniform in Gear.Uniforms do
        table.insert(if uniform.Vip then vip else normal, uniform)
    end
    -- every look gets a drawn preview in its own colours (Util/CosmeticArt)
    local function uniformArt(frame, item)
        CosmeticArt.uniform(frame, item, { Size = UDim2.new(1, 0, 0, 96), LayoutOrder = 2 })
    end
    gearGroup(pages.Style, K("upgrades.uniforms"), 1, normal, function(uniform)
        local percent = math.round(uniform.XpBonus * 100)
        return K("gear.uniform_desc", { n = percent }), { K("gear.bonus"), "+" .. percent .. " %" }
    end, uniformArt, 306)
    gearGroup(pages.Style, K("upgrades.vip"), 10, vip, function(uniform)
        local percent = math.round(uniform.XpBonus * 100)
        return K("gear.vip_desc", { n = percent }), { K("gear.bonus"), "+" .. percent .. " %" }
    end, uniformArt, 306)
    gearGroup(pages.Style, K("upgrades.trails"), 20, Gear.Trails, nil, function(frame, item)
        CosmeticArt.trail(frame, item, { Size = UDim2.new(1, 0, 0, 64), LayoutOrder = 2 })
        Ui.fit(Kit.note(frame, K("gear.trail_desc"), 15, { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 3 }))
    end, 214)

    gearGroup(pages.Style, K("upgrades.auras"), 30, Gear.Auras, nil, function(frame, item)
        CosmeticArt.aura(frame, item, { Size = UDim2.new(1, 0, 0, 78), LayoutOrder = 2 })
        Ui.fit(Kit.note(frame, K("gear.aura_desc"), 15, { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 3 }))
    end, 228)

    -- Pets tab: a turning 3D pet, its tier and bonus
    Kit.caption(pages.Pet, K("upgrades.pets_desc"), { TextSize = 14, LayoutOrder = 0 })
    gearGroup(pages.Pet, K("upgrades.pets"), 1, Gear.Pets, nil, function(frame, item)
        local tier = Gear.PetTiers[item.Tier or ""] or T.Muted
        local stage = Ui.new("Frame", { BackgroundColor3 = Kit.vivid(tier):Lerp(WHITE, 0.22), BorderSizePixel = 0, ClipsDescendants = true, Size = UDim2.new(1, 0, 0, 124), LayoutOrder = 2, Parent = frame })
        Ui.corner(stage, 12)
        Kit.ink(stage, 2.5)
        Kit.sunburst(stage, { Strength = 0.35, SizeConstraint = Enum.SizeConstraint.RelativeYY, Size = UDim2.fromScale(2.4, 2.4) })
        if item.None then
            Ui.text(stage, "\u{2014}", 22, { Size = UDim2.fromScale(1, 1), TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Center })
        else
            PetPreview.new(stage, item.Id)
            local badge = Ui.text(stage, Locale.upper(L("pet.tier." .. item.Tier)), 12, {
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
        local bonus = Kit.note(frame, text, 15, { TextColor3 = if item.Bonus then GOOD else WHITE, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 3 })
        Ui.fit(bonus)
    end, 280)

    -- UI tab: colour swatches of each theme
    Kit.caption(pages.Ui, K("upgrades.themes_desc"), { TextSize = 14, LayoutOrder = 0 })
    gearGroup(pages.Ui, K("upgrades.themes"), 1, Gear.Themes, nil, function(frame, item)
        CosmeticArt.theme(frame, item, nil, { Size = UDim2.new(1, 0, 0, 84), LayoutOrder = 2 })
        Ui.fit(Kit.note(frame, K("gear.theme_desc"), 15, { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 3 }))
    end, 238)

    -- Nametags tab: the real animated tag in front of the player's name
    Kit.caption(pages.Nametag, K("upgrades.nametags_desc"), { TextSize = 14, LayoutOrder = 0 })
    local playerName = game:GetService("Players").LocalPlayer.DisplayName
    gearGroup(pages.Nametag, K("upgrades.nametags"), 1, Gear.Nametags, nil, function(frame, item)
        local stage = Ui.new("Frame", {
            BackgroundColor3 = Color3.fromRGB(24, 30, 66),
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
        local chip = Nametag.chip(row, item, 28)
        if chip then
            chip.LayoutOrder = 1
        end
        local name = Ui.text(row, playerName, 17, {
            Font = Enum.Font.GothamBlack,
            Size = UDim2.fromOffset(0, 28),
            AutomaticSize = Enum.AutomaticSize.X,
            TextWrapped = false,
            LayoutOrder = 2,
        })
        Ui.stroke(name, Color3.fromRGB(8, 8, 12), 1.2).ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
        Kit.ink(stage, 2.5)
        Ui.fit(Kit.note(frame, if item.Effect and item.Effect ~= "None" then item.Effect .. (if item.Glow then " + Glow" else "") else K("gear.tag_desc"), 15, {
            Size = UDim2.new(1, 0, 0, 22),
            LayoutOrder = 3,
        }))
    end, 216)

    local lastSnapshot
    local function paintGear(s)
        local owned = ClientState.get("Owned") or {}
        local equipped = ClientState.get("Equipped") or {}
        table.clear(gearAffordable)
        for id, card in gearCards do
            local item = card.Item
            local inUse = Gear.equippedIn(equipped, item.Slot)
            local isEquipped = inUse ~= nil and inUse.Id == id
            local has = Gear.isOwned(owned, id)
            local button = card.Button
            if isEquipped then
                Kit.setPrice(button, "equipped", "\u{2713} " .. L("shop.in_use"))
            elseif s.Level < (item.Level or 1) then
                Kit.setPrice(button, "locked", "\u{1F512} " .. L("level.unlocks_at", { level = item.Level }))
            elseif has then
                Kit.setPrice(button, "use", if item.Cost == 0 and not owned[id] then L("upgrades.use_free") else L("shop.use"))
            elseif item.Pass then
                Kit.setPrice(button, "premium", "\u{1F6D2} " .. L("store." .. item.Pass .. ".name"))
            elseif item.Exclusive then
                -- pets / auras / rewards that are never sold for money: where to get them
                Kit.setPrice(button, "premium", L("shop.get_" .. string.lower(item.Exclusive)))
            elseif item.Vip and Gear.VipGamePassId > 0 then
                Kit.setPrice(button, "premium", "\u{2B50} " .. L("shop.vip_buy"))
            elseif s.Balance >= item.Cost then
                Kit.setPrice(button, "buy", Format.money(item.Cost))
                gearAffordable[card.Tab or ""] = true
            else
                Kit.setPrice(button, "need", L("shop.need", { amount = Format.money(item.Cost) }), s.Balance / math.max(item.Cost, 1))
            end
            card.Stroke.Color = if isEquipped then WHITE else B.Ink
        end
        paintBadges()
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

            table.clear(upgradeAffordable)
            for id, card in cards do
                local upgrade = Config.Upgrades[id]
                local tier = s.Upgrades[id] or 0
                local cost = Upgrades.getCost(id, tier)
                local unlockLevel = Progression.upgradeUnlockLevel(id, tier)
                card.Tier.Text = tier .. " / " .. upgrade.MaxLevel
                card.Fill.Size = UDim2.fromScale(tier / math.max(upgrade.MaxLevel, 1), 1)
                card.Now.Text = if tier > 0 then Upgrades.effectText(id, tier) else "-"
                card.After.Text = if cost then Upgrades.effectText(id, tier + 1) else "\u{1F451} MAX"
                local canBuy = false
                if not cost then
                    Kit.setPrice(card.Button, "maxed", "\u{2713} " .. L("shop.maxed"))
                elseif s.Level < unlockLevel then
                    Kit.setPrice(card.Button, "locked", "\u{1F512} " .. L("level.unlocks_at", { level = unlockLevel }))
                elseif s.Balance >= cost then
                    canBuy = true
                    Kit.setPrice(card.Button, "buy", Format.money(cost))
                    upgradeAffordable[card.Tab] = true
                else
                    Kit.setPrice(card.Button, "need", L("shop.need", { amount = Format.money(cost) }), s.Balance / math.max(cost, 1))
                end
                card.Stroke.Color = if canBuy then WHITE else B.Ink
            end
            paintBadges()
        end,
    }
end

return Section
