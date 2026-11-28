--!nonstrict
--[[
    TopBarController - round buttons at the top right for the extras: Daily reward (🎁),
    Team (👥), Leaderboard (🏆), the Starter Pack (⭐, only until it is owned) and Promotion
    (🎖️, from Config.Rebirth.ShowLevel), plus a money boost timer when a boost is running.

    UiBus state "TopBarBottom" = the pixel y where the bar (and the boost timer, when shown)
    ends, so the HUD's side buttons start below it instead of under it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))
local Rebirth = require(Shared:WaitForChild("Rebirth"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local UiBus = require(Util:WaitForChild("UiBus"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local L, K = Locale.get, Locale.token

local BUTTON = 78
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
        Position = UDim2.new(1, -16, 0, 12),
        Size = UDim2.fromOffset(0, BUTTON),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Parent = gui,
    })
    local list = Ui.list(bar, 10, Enum.FillDirection.Horizontal)
    list.HorizontalAlignment = Enum.HorizontalAlignment.Right
    local scale = Ui.new("UIScale", { Parent = bar })

    local entries = {}
    for index, spec in BUTTONS do
        local button = Ui.new("TextButton", {
            Name = "TopButton_" .. spec.Id,
            LayoutOrder = index,
            Size = UDim2.fromOffset(BUTTON, BUTTON),
            BackgroundColor3 = T.Card,
            BackgroundTransparency = 0.04,
            AutoButtonColor = false,
            Text = "",
            Parent = bar,
        })
        Ui.corner(button, BUTTON / 2)
        local stroke = Ui.stroke(button, spec.Color:Lerp(T.Card, 0.35), 2.5)
        local icon = Ui.text(button, spec.Icon, 34, { Name = "Icon", Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 44), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        Ui.fit(Ui.text(button, K("top." .. spec.Id), 11, { Name = "Label", Position = UDim2.new(0, 6, 1, -26), Size = UDim2.new(1, -12, 0, 16), Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false }))
        local badge = Ui.text(button, "!", 13, {
            Name = "Badge",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 4, 0, -4),
            Size = UDim2.fromOffset(24, 24),
            BackgroundColor3 = T.Danger,
            BackgroundTransparency = 0,
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            Visible = false,
            ZIndex = 3,
        })
        Ui.corner(badge, 12)
        Ui.stroke(badge, Color3.new(1, 1, 1), 1.5)
        Anim.press(button, "Click")
        button.Activated:Connect(function()
            UiBus.call(spec.Action)
        end)
        local entry = { Button = button, Stroke = stroke, Icon = icon, Badge = badge, Spec = spec }
        entries[spec.Id] = entry
        UiBus.observe(spec.OpenState, function(open)
            button.BackgroundColor3 = if open then spec.Color:Lerp(T.Card, 0.7) else T.Card
            stroke.Color = if open then spec.Color else spec.Color:Lerp(T.Card, 0.35)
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
        Position = UDim2.new(1, -16, 0, 12 + BUTTON + 8),
        Size = UDim2.fromOffset(170, 34),
        BackgroundColor3 = Color3.fromRGB(40, 32, 8),
        BackgroundTransparency = 0,
        Font = Enum.Font.GothamBlack,
        TextColor3 = Color3.fromRGB(255, 214, 60),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        Visible = false,
    })
    Ui.corner(boost, 17)
    Ui.stroke(boost, Color3.fromRGB(255, 200, 40), 1.5)
    local currentScale = 1
    local function publishBottom()
        local bottom = 12 + BUTTON * currentScale
        if boost.Visible then
            bottom = 12 + (BUTTON + 8) * currentScale + boost.Size.Y.Offset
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
        local s = math.clamp(viewport.X / 1600, 0.6, 1.05)
        scale.Scale = s
        currentScale = s
        boost.Position = UDim2.new(1, -16, 0, 12 + (BUTTON + 8) * s)
        publishBottom()
    end
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    fit()

    -- gentle bob on the starter star
    local t = 0
    RunService.RenderStepped:Connect(FrameBudget.wrap("TopBar", function(dt)
        t += dt
        if starter.Button.Visible then
            starter.Icon.Rotation = math.sin(t * 3) * 12
            starter.Stroke.Transparency = (math.sin(t * 4) + 1) * 0.25
        end
    end))
end

return TopBarController
