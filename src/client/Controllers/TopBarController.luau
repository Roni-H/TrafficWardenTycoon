--!nonstrict
--[[
    TopBarController - round buttons at the top right for the extras: Daily reward (🎁),
    Team (👥), Leaderboard (🏆), the Starter Pack (⭐, only until it is owned) and Promotion
    (🎖️, from Config.Rebirth.ShowLevel), plus a money boost timer when a boost is running.
    Phones (UiBus "HudPhone"): icon-only navy buttons up in Roblox's own top bar row, out at
    the screen's real right edge; Starter Pack, Daily and Team move into a "..." menu there,
    together with Map and Company (the HUD has no buttons for those on phones), and the
    Settings window gets a gear button next to the Top 10.

    UiBus state "TopBarBottom" = the pixel y where the bar (and the boost timer, when shown)
    ends, so the HUD's side buttons start below it instead of under it. "TopBarLeft" = the
    row's left x on phones (nil elsewhere): the guide card sits in the top bar row beside it.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))
local Rebirth = require(Shared:WaitForChild("Rebirth"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local SafeArea = require(Util:WaitForChild("SafeArea"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

-- Same button, size, gap and margin as the HUD's side buttons (Kit.navButton): the row
-- here and the column there read as one piece of navigation.
local BUTTON = 64
local BUTTON_COMPACT = 46 -- phones: icon only, up in Roblox's top bar row
local GAP = 8
local MARGIN = 14
-- phones: the row's gap to the screen's real right edge (clear of the rounded corner)
local EDGE_PHONE = 40 -- (rounded screen corners clip anything closer, the "!" badges too)
local MENU_WIDTH = 200
local MENU_ROW = 46
-- PhoneMenu: on phones the button is in the "..." menu instead of the row
local BUTTONS = {
    { Id = "Starter", Icon = "\u{2B50}", Color = Color3.fromRGB(255, 200, 40), Action = "ToggleStarterPack", OpenState = "StarterOpen", PhoneMenu = true },
    { Id = "Daily", Icon = "\u{1F381}", Color = Color3.fromRGB(255, 110, 170), Action = "ToggleDaily", OpenState = "DailyOpen", PhoneMenu = true },
    { Id = "Team", Icon = "\u{1F465}", Color = Color3.fromRGB(190, 140, 255), Action = "ToggleParty", OpenState = "PartyOpen", PhoneMenu = true },
    { Id = "Top", Icon = "\u{1F3C6}", Color = Color3.fromRGB(255, 214, 60), Action = "ToggleLeaderboard", OpenState = "LeaderboardOpen" },
    -- PhoneOnly: the Settings window (a side button on bigger screens)
    { Id = "Settings", Icon = "\u{2699}\u{FE0F}", TextKey = "side.Phone", Color = Color3.fromRGB(255, 196, 61), Action = "ToggleSettings", OpenState = "SettingsOpen", PhoneOnly = true },
    { Id = "Rebirth", Icon = "\u{1F396}\u{FE0F}", Color = Color3.fromRGB(255, 170, 40), Action = "ToggleRebirth", OpenState = "RebirthOpen" },
}
-- the phone's "..." menu, top to bottom (Id = a BUTTONS entry whose visibility and badge it
-- mirrors, or one of its own)
local MENU = {
    { Id = "Starter", Icon = "\u{2B50}", TextKey = "top.Starter", Action = "ToggleStarterPack" },
    { Id = "Daily", Icon = "\u{1F381}", TextKey = "top.Daily", Action = "ToggleDaily" },
    { Id = "Team", Icon = "\u{1F465}", TextKey = "top.Team", Action = "ToggleParty" },
    { Id = "Map", Icon = "\u{1F5FA}\u{FE0F}", TextKey = "side.Map", Action = "ToggleMap" },
    { Id = "Company", Icon = "\u{1F3E2}", TextKey = "side.Company", Action = "ToggleCompany" },
}

local TopBarController = {}

function TopBarController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local gui = Ui.new("ScreenGui", {
        Name = "TopBar",
        ResetOnSpawn = false,
        -- phones: the row reaches past the safe area to the real screen edge
        ClipToDeviceSafeArea = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 4,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local bar = Ui.new("Frame", {
        Name = "Bar",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -MARGIN, 0, MARGIN),
        Size = UDim2.fromOffset(0, BUTTON),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Parent = gui,
    })
    local list = Ui.list(bar, GAP, Enum.FillDirection.Horizontal)
    list.HorizontalAlignment = Enum.HorizontalAlignment.Right
    local scale = Ui.new("UIScale", { Parent = bar })
    -- how much of the top-right corner the row takes (TutorialController keeps its card
    -- clear of it on narrow screens)
    local function publishWidth()
        -- phones: the row is up in Roblox's top bar, out of the guide card's way
        local inTopBar = gui.IgnoreGuiInset
        UiBus.set("TopBarWidth", if inTopBar then 0 else math.ceil(bar.AbsoluteSize.X + MARGIN))
    end
    bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(publishWidth)
    task.defer(publishWidth)
    -- phones: where the row starts (the guide card fits in the top bar row left of it)
    local function publishLeft()
        UiBus.set("TopBarLeft", if gui.IgnoreGuiInset then math.floor(bar.AbsolutePosition.X) else nil)
    end
    bar:GetPropertyChangedSignal("AbsolutePosition"):Connect(publishLeft)

    -- Roblox's own player list sits in the same corner and swallows every click on these
    -- buttons (and on the side buttons under them when the server is full). The game has
    -- its own Top 10 and Team windows, so the list is turned off.
    task.spawn(function()
        for _ = 1, 10 do
            if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, false) then
                break
            end
            task.wait(0.5)
        end
    end)

    local entries = {}
    for index, spec in BUTTONS do
        local nav = Kit.navButton(bar, {
            Name = "TopButton_" .. spec.Id,
            Icon = spec.Icon,
            Text = K(spec.TextKey or ("top." .. spec.Id)),
            Color = spec.Color,
            Order = index,
            Size = BUTTON,
            OnClick = function()
                UiBus.call(spec.Action)
            end,
        })
        local entry = { Button = nav.Button, Stroke = nav.Stroke, Icon = nav.Icon, Badge = nav.Badge, Spec = spec, Nav = nav }
        entries[spec.Id] = entry
        UiBus.observe(spec.OpenState, function(open)
            nav.setOpen(open == true)
        end)
    end

    -- Phones: "..." at the end of the row opens a small menu under it with the PhoneMenu
    -- buttons, Map and Company. A tap outside it (or on "..." again) closes it.
    local phoneMode = false
    local more = Kit.navButton(bar, {
        Name = "TopButton_More",
        Icon = "\u{2022}\u{2022}\u{2022}",
        Text = "",
        Color = Kit.PhoneTint,
        Order = #BUTTONS + 1,
        Size = BUTTON,
    })
    more.Button.Visible = false
    more.Icon.Font = Kit.Font.Display
    more.Icon.TextColor3 = Color3.new(1, 1, 1)
    local catcher = Ui.new("TextButton", {
        Name = "MenuCatcher",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        ZIndex = 0,
        Parent = gui,
    })
    local menu = Ui.new("Frame", {
        Name = "Menu",
        AnchorPoint = Vector2.new(1, 0),
        Size = UDim2.fromOffset(MENU_WIDTH, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 0.04,
        Visible = false,
        ZIndex = 3,
        Parent = gui,
    })
    Kit.surface(menu, Kit.PhoneTint, 18)
    Ui.padding(menu, 8, 8)
    Ui.list(menu, 6)
    local function setMenu(open)
        if menu.Visible == open then
            return
        end
        menu.Visible = open
        catcher.Visible = open
        more.setOpen(open)
        if open then
            Anim.pop(menu)
        end
    end
    more.Button.Activated:Connect(function()
        setMenu(not menu.Visible)
    end)
    catcher.Activated:Connect(function()
        setMenu(false)
    end)
    local menuItems = {}
    for index, item in MENU do
        local row = Ui.new("TextButton", {
            Name = "Item_" .. item.Id,
            Size = UDim2.new(1, 0, 0, MENU_ROW),
            BackgroundColor3 = Kit.PhoneTint:Lerp(T.Card, 0.72),
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = index,
            Parent = menu,
        })
        Ui.corner(row, 12)
        Ui.text(row, item.Icon, 24, {
            Name = "Icon",
            Position = UDim2.fromOffset(4, 0),
            Size = UDim2.fromOffset(38, MENU_ROW),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        Ui.fit(Ui.text(row, K(item.TextKey), 16, {
            Name = "Label",
            Position = UDim2.fromOffset(48, 0),
            Size = UDim2.new(1, -86, 1, 0),
            Font = Kit.Font.Display,
            TextWrapped = false,
        }))
        local badge = Kit.badge(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0) })
        Anim.press(row, "Click")
        row.Activated:Connect(function()
            setMenu(false)
            UiBus.call(item.Action)
        end)
        menuItems[item.Id] = { Row = row, Badge = badge }
    end

    -- the menu mirrors its buttons (shown / badge); "..." gets a "!" when any of them has one
    local function syncMenu()
        local anyBadge = false
        for _, item in MENU do
            local source, mine = entries[item.Id], menuItems[item.Id]
            if source then
                mine.Row.Visible = source.Wanted ~= false
                mine.Badge.Visible = mine.Row.Visible and source.Badge.Visible
                mine.Badge.Text = source.Badge.Text
                anyBadge = anyBadge or mine.Badge.Visible
            end
        end
        more.Badge.Visible = phoneMode and anyBadge
    end
    -- entry.Wanted = the button's own rule (e.g. Starter until owned); phones move the
    -- PhoneMenu ones into the menu
    local function applyRow()
        for _, entry in entries do
            local spec = entry.Spec
            entry.Button.Visible = entry.Wanted ~= false and not (phoneMode and spec.PhoneMenu) and (phoneMode or not spec.PhoneOnly)
        end
        more.Button.Visible = phoneMode
        if not phoneMode then
            setMenu(false)
        end
        syncMenu()
    end

    -- Starter: shown until owned, with a shine
    local starter = entries.Starter
    local function renderStarter()
        local pack = ClientState.get("StarterPack")
        -- no pass yet (GamePassId 0): only in Studio, so live players never see a 'Coming soon' card
        local onSale = Config.StarterPack.GamePassId > 0 or game:GetService("RunService"):IsStudio()
        starter.Wanted = onSale and not (pack and pack.Owned)
        applyRow()
    end
    ClientState.observe("StarterPack", renderStarter)
    renderStarter()
    -- Daily: "!" while today's reward waits
    ClientState.observe("Daily", function(daily)
        entries.Daily.Badge.Visible = daily ~= nil and daily.CanClaim == true
        syncMenu()
    end)
    -- Promotion: shown near the top level or once promoted, "!" when it can be done now
    local rebirthEntry = entries.Rebirth
    local function renderRebirth()
        local count = player:GetAttribute("Rebirths") or 0
        local level = ClientState.get("Level") or 1
        rebirthEntry.Wanted = count > 0 or level >= Config.Rebirth.ShowLevel
        rebirthEntry.Badge.Visible = Rebirth.blocker(level, ClientState.get("Money") or 0, count) == nil
        applyRow()
    end
    ClientState.observe("Level", renderRebirth)
    ClientState.observe("Money", renderRebirth)
    player:GetAttributeChangedSignal("Rebirths"):Connect(renderRebirth)
    renderRebirth()
    -- Team: number of pending invites
    ClientState.observe("Party", function(party)
        local count = party and #party.Invites or 0
        entries.Team.Badge.Visible = count > 0
        entries.Team.Badge.Text = tostring(count)
        syncMenu()
    end)

    -- Boost timer under the bar
    local boost = Ui.text(gui, "", 15, {
        Name = "Boost",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -MARGIN, 0, MARGIN + BUTTON + GAP),
        Size = UDim2.fromOffset(170, 34),
        BackgroundColor3 = Color3.fromRGB(40, 32, 8),
        BackgroundTransparency = 0,
        Font = Kit.Font.Display,
        TextColor3 = Color3.fromRGB(255, 214, 60),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        Visible = false,
    })
    Ui.corner(boost, 17)
    Ui.stroke(boost, Color3.fromRGB(255, 200, 40), 1.5)
    local currentScale, currentSize, barTop, insetY = 1, BUTTON, MARGIN, 0
    local function publishBottom()
        -- in the HUD's coordinates (under Roblox's top bar): on phones the row sits in the top
        -- bar itself, so only what pokes out below it counts
        local bottom = barTop + currentSize * currentScale
        if boost.Visible then
            bottom += GAP * currentScale + boost.Size.Y.Offset
        end
        UiBus.set("TopBarBottom", math.max(math.ceil(bottom - insetY), 0))
    end
    local function renderBoost()
        -- EconomyService sends only the end time (server clock); count down to it here
        local ends = player:GetAttribute("MoneyBoostEnds")
        local seconds = if type(ends) == "number" then math.max(math.ceil(ends - Workspace:GetServerTimeNow()), 0) else 0
        local multiplier = player:GetAttribute("MoneyBoost")
        local wasVisible = boost.Visible
        if multiplier and seconds > 0 then
            boost.Visible = true
            boost.Text = string.format("\u{1F4B0} %sx  %d:%02d", tostring(multiplier), math.floor(seconds / 60), seconds % 60)
        else
            boost.Visible = false
        end
        if boost.Visible ~= wasVisible then
            publishBottom()
        end
    end
    player:GetAttributeChangedSignal("MoneyBoostEnds"):Connect(renderBoost)
    player:GetAttributeChangedSignal("MoneyBoost"):Connect(renderBoost)
    renderBoost()
    task.spawn(function()
        while true do
            task.wait(1)
            if boost.Visible or player:GetAttribute("MoneyBoostEnds") then
                renderBoost()
            end
        end
    end)

    local function fit()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        -- phones: icon-only buttons at full size, like the side buttons (HudController decides
        -- what a phone is and publishes it as "HudPhone")
        local compact = UiBus.get("HudPhone") == true or viewport.Y < Kit.CompactHeight
        local s = if compact then 1 else Kit.hudScale(viewport)
        local size = if compact then BUTTON_COMPACT else BUTTON
        for _, entry in entries do
            -- phones: the navy phone look, icon only
            entry.Nav.setPhone(compact, size, size, false)
        end
        more.setPhone(compact, size, size, false)
        more.Icon.TextSize = math.floor(size * 0.4)
        if phoneMode ~= compact then
            phoneMode = compact
            applyRow()
        end
        bar.Size = UDim2.fromOffset(0, size)
        list.Padding = UDim.new(0, if compact then 6 else GAP)
        scale.Scale = s
        currentScale, currentSize = s, size
        if compact then
            -- phones: in Roblox's own top bar row, right of its menu buttons, so the screen
            -- under it stays free for the side column
            gui.IgnoreGuiInset = true
            -- the top bar's height (TopbarInset is 0 until Roblox has laid its bar out)
            insetY = math.max(GuiService.TopbarInset.Max.Y, GuiService:GetGuiInset().Y)
            barTop = math.max(math.floor((insetY - size) / 2), 4)
        else
            gui.IgnoreGuiInset = false
            insetY = 0
            barTop = MARGIN
        end
        -- phones: out at the screen's real right edge, in the room the safe area leaves
        -- beside the notch / rounded corners (a negative gap = right of the gui's own edge)
        local extra = SafeArea.rightExtra()
        local edge = if compact then EDGE_PHONE - extra else MARGIN
        bar.Position = UDim2.new(1, -edge, 0, barTop)
        boost.Position = UDim2.new(1, -edge, 0, barTop + (size + GAP) * s)
        -- (the row is above the notch, the menu reaches down beside it: clear of it)
        local menuEdge = if compact then SafeArea.rightGap(EDGE_PHONE) else MARGIN
        menu.Position = UDim2.new(1, -menuEdge, 0, barTop + size + 8)
        publishBottom()
        publishWidth()
        publishLeft()
    end
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    UiBus.observe("HudPhone", fit)
    GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
    SafeArea.Changed:Connect(fit)
    fit()

    -- The starter star rocks gently while the button shows (two looping tweens, no per-frame
    -- code); they stop when the pack is owned.
    local rock = TweenService:Create(starter.Icon, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 12 })
    local glow = TweenService:Create(starter.Stroke, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.5 })
    local function shine()
        if starter.Button.Visible and Anim.enabled() then
            starter.Icon.Rotation = -12
            rock:Play()
            glow:Play()
        else
            rock:Cancel()
            glow:Cancel()
            starter.Icon.Rotation = 0
            starter.Stroke.Transparency = 0
        end
    end
    starter.Button:GetPropertyChangedSignal("Visible"):Connect(shine)
    shine()
end

return TopBarController
