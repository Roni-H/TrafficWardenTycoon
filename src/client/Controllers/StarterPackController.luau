--!nonstrict
--[[
    StarterPackController - the Starter Pack offer: a golden card with spinning light rays,
    the three things inside (money, the exclusive Starter Racer, 4x money for 60 minutes)
    and a big Robux button. It opens once per session when the game starts (after the
    intro) for players who don't own it, and from the ⭐ button. It can always be closed -
    Roblox rules don't allow forcing a purchase.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local L, K = Locale.get, Locale.token
local GOLD = Color3.fromRGB(255, 200, 40)
local GOLD_DEEP = Color3.fromRGB(200, 120, 10)

local StarterPackController = {}

function StarterPackController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local gui = Ui.new("ScreenGui", {
        Name = "StarterPack",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 15,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local dim = Ui.new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, AutoButtonColor = false, Text = "", Parent = gui })
    local holder = Ui.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(760, 520), BackgroundTransparency = 1, Parent = gui })
    local scale = Ui.new("UIScale", { Parent = holder })

    -- spinning light rays behind the card
    local rays = Ui.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(1100, 1100), BackgroundTransparency = 1, Parent = holder })
    for index = 1, 6 do
        local ray = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(90, 1100),
            Rotation = index * 30,
            BackgroundColor3 = GOLD,
            BackgroundTransparency = 0.55,
            BorderSizePixel = 0,
            Parent = rays,
        })
        Ui.new("UIGradient", {
            Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }),
            Rotation = 90,
            Parent = ray,
        })
    end

    -- bright shop look (Computer/ShopKit "Bright theme"): a golden card with a dark outline
    local Kit = Ui.Kit
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    local card = Ui.new("Frame", { Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(720, 480), BackgroundColor3 = WHITE, Active = true, Parent = holder })
    Ui.corner(card, 28)
    Ui.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(246, 188, 44), Color3.fromRGB(218, 98, 14)), Rotation = 90, Parent = card })
    Kit.ink(card, 4)
    Kit.pattern(card, { Transparency = 0.8 })
    -- it can always be closed (Roblox rules: no forced purchases)
    Kit.closeX(card, function()
        StarterPackController.close()
    end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), ZIndex = 5 })

    local _, ribbonLabel = Kit.ribbon(card, L("starter.once"), B.Red, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.fromOffset(0, 36),
        Rotation = -3,
    })
    ribbonLabel.Size = UDim2.fromOffset(0, 36)
    ribbonLabel.TextSize = 17
    local title = Kit.fitText(Kit.title(card, "\u{2B50} " .. L("starter.title") .. " \u{2B50}", 44, { Position = UDim2.fromOffset(70, 30), Size = UDim2.new(1, -140, 0, 56), TextXAlignment = Enum.TextXAlignment.Center }), 20)
    Ui.fit(Ui.text(card, L("starter.subtitle"), 17, { Position = UDim2.fromOffset(40, 92), Size = UDim2.new(1, -80, 0, 24), Font = Enum.Font.GothamBold, TextColor3 = B.Ink, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false }))

    local tiles = Ui.new("Frame", { Position = UDim2.fromOffset(36, 128), Size = UDim2.new(1, -72, 0, 200), BackgroundTransparency = 1, Parent = card })
    local tileList = Ui.list(tiles, 16, Enum.FillDirection.Horizontal)
    tileList.HorizontalAlignment = Enum.HorizontalAlignment.Center
    local tileLabels = {}
    for index, spec in {
        { Art = "cash", Key = "starter.item_money", Color = B.Lime },
        { Art = "car", Key = "starter.item_car", Color = B.Pink },
        { Art = "bolt", Key = "starter.item_boost", Color = B.Cyan },
    } do
        local tile = Kit.brightCard(tiles, spec.Color, { Name = "Tile" .. index, Size = UDim2.fromOffset(200, 200), LayoutOrder = index })
        Kit.sunburst(tile, { Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(260, 260), SizeConstraint = Enum.SizeConstraint.RelativeXY, Strength = 0.28 })
        local icon = Kit.icon(tile, spec.Art, 92, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12) })
        if index == 2 then
            -- the real Starter Racer instead of a drawing (Computer/ShopKit, a still picture)
            local view = Kit.carView(tile, "StarterRacer", { Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, 106) })
            if view then
                icon.Visible = false
            end
        end
        local big = Kit.fitText(Kit.title(tile, "", 24, { Position = UDim2.fromOffset(8, 110), Size = UDim2.new(1, -16, 0, 30), TextXAlignment = Enum.TextXAlignment.Center }), 13)
        local small = Kit.note(tile, "", 15, { Position = UDim2.fromOffset(10, 142), Size = UDim2.new(1, -20, 0, 50), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top })
        Ui.new("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 11, Parent = small })
        small.TextScaled = true
        tileLabels[index] = { Big = big, Small = small, Icon = icon }
    end

    local buy = Kit.chunky(card, "", B.Green, function()
        StarterPackController.buy()
    end, { Name = "Buy", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -30), Size = UDim2.fromOffset(380, 76), TextSize = 32 })

    local function render()
        local pack = ClientState.get("StarterPack")
        if not pack then
            return
        end
        tileLabels[1].Big.Text = Format.money(pack.Money or 0)
        tileLabels[1].Small.Text = L("starter.item_money_desc")
        tileLabels[2].Big.Text = L("gear." .. (pack.Car or "StarterRacer"))
        tileLabels[2].Small.Text = L("starter.item_car_desc")
        tileLabels[3].Big.Text = L("starter.item_boost_big", { x = pack.Boost and pack.Boost.Multiplier or 4 })
        tileLabels[3].Small.Text = L("starter.item_boost_desc", { min = pack.Boost and pack.Boost.Minutes or 60 })
        if pack.Owned then
            buy.Text = "\u{2714} " .. L("starter.owned_button")
        elseif (pack.PassId or 0) > 0 then
            buy.Text = "\u{E002} " .. tostring(pack.Price) .. "  \u{b7}  " .. L("starter.buy")
        elseif pack.TestMode then
            buy.Text = L("starter.buy_test")
        else
            buy.Text = L("starter.soon_button")
        end
    end
    ClientState.observe("StarterPack", render)

    local t = 0
    RunService.RenderStepped:Connect(FrameBudget.wrap("StarterPack", function(dt)
        if not gui.Enabled then
            return
        end
        t += dt
        rays.Rotation = (rays.Rotation + dt * 12) % 360
        buy.Size = UDim2.fromOffset(380 + math.sin(t * 5) * 10, 76 + math.sin(t * 5) * 3)
        for index, tile in tileLabels do
            tile.Icon.Rotation = math.sin(t * 2.4 + index) * 8
        end
    end))

    local busy = false
    function StarterPackController.buy()
        if busy then
            return
        end
        local pack = ClientState.get("StarterPack")
        if pack and pack.Owned then
            StarterPackController.close()
            return
        end
        busy = true
        local remote = Remotes.getFunction("StarterPackBuy")
        local ok, result = pcall(remote.InvokeServer, remote)
        busy = false
        if not ok or type(result) ~= "table" then
            UiBus.call("Toast", K("reason.connection"), "bad")
            return
        end
        if result.reason then
            UiBus.call("Toast", result.reason, if result.ok then "good" else "bad")
        end
        if result.ok and not result.prompted then
            Sfx.play("Cash")
            Sfx.play("LevelUp")
            StarterPackController.close()
        end
    end
    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, _, purchased)
        if who == player and purchased then
            Sfx.play("LevelUp")
            StarterPackController.close()
        end
    end)

    local function fit()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        -- phones: use the whole height, and keep the captions at a readable size
        local margin = if viewport.Y < Ui.Kit.CompactHeight then 0 else 24
        local height = if viewport.Y < Ui.Kit.CompactHeight then 496 else 540 -- the card is 480 tall
        scale.Scale = math.clamp(math.min((viewport.X - 24) / 760, (viewport.Y - margin) / height), 0.45, 1.15)
        Ui.Kit.textScale(holder, if scale.Scale < 0.95 then 1 else scale.Scale)
        Ui.Kit.readable(holder, scale.Scale)
    end
    function StarterPackController.open()
        if gui.Enabled then
            return
        end
        fit()
        render()
        gui.Enabled = true
        local target = scale.Scale
        scale.Scale = target * 0.6
        Anim.tween(scale, 0.45, { Scale = target }, Enum.EasingStyle.Back)
        Sfx.play("LevelUp")
        UiBus.set("StarterOpen", true)
    end
    function StarterPackController.close()
        gui.Enabled = false
        UiBus.set("StarterOpen", false)
    end
    UiBus.register("ToggleStarterPack", function()
        if gui.Enabled then
            StarterPackController.close()
        else
            StarterPackController.open()
        end
    end)
    dim.Activated:Connect(StarterPackController.close)
    UserInputService.InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode == Enum.KeyCode.Escape and gui.Enabled then
            StarterPackController.close()
        end
    end)

    -- once per session, right after the intro
    local shown = false
    Remotes.get("StarterPackOpen").OnClientEvent:Connect(function()
        if shown then
            return
        end
        shown = true
        task.spawn(function()
            task.wait(1)
            while UiBus.get("IntroPlaying") do
                task.wait(0.5)
            end
            -- brand-new players first get hooked: no pop-ups until the guide has shown the office and property
            while true do
                local tutorial = ClientState.get("Tutorial")
                local busy = UiBus.get("TabletOpen") or UiBus.get("UpgradesOpen") or UiBus.get("CarsOpen")
                    or UiBus.get("PhoneOpen") or UiBus.get("ComputerOpen")
                if not busy and not (tutorial and tutorial.Step and tutorial.Step <= 6) then -- 6 = Property (TutorialService.STEPS)
                    break
                end
                task.wait(1)
            end
            task.wait(1.5)
            local pack = ClientState.get("StarterPack")
            if not (pack and pack.Owned) then
                StarterPackController.open()
            end
        end)
    end)
end

return StarterPackController
