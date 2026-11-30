--!nonstrict
--[[
    TopBarController - round buttons at the top right for the extras: Daily reward (🎁),
    Team (👥), Leaderboard (🏆), the Starter Pack (⭐, only until it is owned) and Promotion
    (🎖️, from Config.Rebirth.ShowLevel), plus a money boost timer when a boost is running.

    UiBus state "TopBarBottom" = the pixel y where the bar (and the boost timer, when shown)
    ends, so the HUD's side buttons start below it instead of under it.
]]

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
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

-- Same button, size, gap and margin as the HUD's side buttons (Kit.navButton): the row
-- here and the column there read as one piece of navigation.
local BUTTON = 64
local BUTTON_COMPACT = 48 -- phones: icon only
local GAP = 8
local MARGIN = 14
local BUTTONS = {
    { Id = "Starter", Icon = "\u{2B50}", Color = Color3.fromRGB(255, 200, 40), Action = "ToggleStarterPack", OpenState = "StarterOpen" },
    { Id = "Daily", Icon = "\u{1F381}", Color = Color3.fromRGB(255, 110, 170), Action = "ToggleDaily", OpenState = "DailyOpen" },
    { Id = "Team", Icon = "\u{1F465}", Color = Color3.fromRGB(190, 140, 255), Action = "ToggleParty", OpenState = "PartyOpen" },
    { Id = "Top", Icon = "\u{1F3C6}", Color = Color3.fromRGB(255, 214, 60), Action = "ToggleLeaderboard", OpenState = "LeaderboardOpen" },
    { Id = "Rebirth", Icon = "\u{1F396}\u{FE0F}", Color = Color3.fromRGB(255, 170, 40), Action = "ToggleRebirth", OpenState = "RebirthOpen" },
}

local TopBarController = {}

function TopBarController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local gui = Ui.new("ScreenGui", {
        Name = "TopBar",
        ResetOnSpawn = false,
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
            Text = K("top." .. spec.Id),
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

    -- Starter: shown until owned, with a shine
    local starter = entries.Starter
    local function renderStarter()
        local pack = ClientState.get("StarterPack")
        starter.Button.Visible = not (pack and pack.Owned)
    end
    ClientState.observe("StarterPack", renderStarter)
    renderStarter()
    -- Daily: "!" while today's reward waits
    ClientState.observe("Daily", function(daily)
        entries.Daily.Badge.Visible = daily ~= nil and daily.CanClaim == true
    end)
    -- Promotion: shown near the top level or once promoted, "!" when it can be done now
    local rebirthEntry = entries.Rebirth
    local function renderRebirth()
        local count = player:GetAttribute("Rebirths") or 0
        local level = ClientState.get("Level") or 1
        rebirthEntry.Button.Visible = count > 0 or level >= Config.Rebirth.ShowLevel
        rebirthEntry.Badge.Visible = Rebirth.blocker(level, ClientState.get("Money") or 0, count) == nil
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
    local currentScale, currentSize = 1, BUTTON
    local function publishBottom()
        local bottom = MARGIN + currentSize * currentScale
        if boost.Visible then
            bottom += GAP * currentScale + boost.Size.Y.Offset
        end
        UiBus.set("TopBarBottom", math.ceil(bottom))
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
        -- phones: icon-only buttons at full size, like the side buttons
        local compact = viewport.Y < Kit.CompactHeight
        local s = if compact then 1 else Kit.hudScale(viewport)
        local size = if compact then BUTTON_COMPACT else BUTTON
        for _, entry in entries do
            entry.Nav.setCompact(compact, size)
        end
        bar.Size = UDim2.fromOffset(0, size)
        list.Padding = UDim.new(0, if compact then 6 else GAP)
        scale.Scale = s
        currentScale, currentSize = s, size
        boost.Position = UDim2.new(1, -MARGIN, 0, MARGIN + (size + GAP) * s)
        publishBottom()
    end
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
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
