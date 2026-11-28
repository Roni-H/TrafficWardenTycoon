--!nonstrict
--[[
    CosmeticsController - the looks bought in the Upgrades and Cars menus that the client draws:

      Nametags   over every other player's head: their tag (player attribute Nametag, set by
                 GearService) in front of their name. Replaces Roblox's own name display.
      UI theme   the local player's Equipped.Theme recolours Shared Ui.Theme and everything
                 already on screen (exact colour swap), so every menu follows at once.
      Rare cars  animates the rarity tags over parked cars (CollectionService RarityTag) and
                 rainbow paint / glow (RarityRainbow) on cars and patrol cars. A tag appears
                 only after a correct ticket (ViolationService); then it pops up with a chime
                 and, from Ultra Rare up, a burst of sparkles (celebrate).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gear = require(Shared:WaitForChild("Gear"))
local Rarity = require(Shared:WaitForChild("Rarity"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Nametag = require(Util:WaitForChild("Nametag"))
local Sfx = require(Util:WaitForChild("Sfx"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local CosmeticsController = {}

local CELEBRATE_HEAR = 70 -- studs: only wardens near the car hear the reveal

local THEME_KEYS = { "Background", "Surface", "Card", "CardStroke", "Tile", "TileHover", "Accent", "AccentDeep", "OnAccent", "Amber", "AmberBg" }

-- Nametags over heads ---------------------------------------------------------------------

local tagGuis = {} -- [player] = BillboardGui
local tagFolder

local function buildNametag(player)
    if tagGuis[player] then
        tagGuis[player]:Destroy()
        tagGuis[player] = nil
    end
    local character = player.Character
    local head = character and character:FindFirstChild("Head")
    if not head then
        return
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid then
        humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Nametag_" .. player.UserId
    billboard.Adornee = head
    billboard.Size = UDim2.fromOffset(420, 36)
    billboard.StudsOffset = Vector3.new(0, 2.5, 0)
    billboard.MaxDistance = 110
    billboard.LightInfluence = 0
    billboard.ResetOnSpawn = false
    local row = Instance.new("Frame")
    row.BackgroundTransparency = 1
    row.Size = UDim2.fromScale(1, 1)
    row.Parent = billboard
    local list = Instance.new("UIListLayout")
    list.FillDirection = Enum.FillDirection.Horizontal
    list.HorizontalAlignment = Enum.HorizontalAlignment.Center
    list.VerticalAlignment = Enum.VerticalAlignment.Center
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 6)
    list.Parent = row
    local chip = Nametag.chip(row, Gear.byId[player:GetAttribute("Nametag") or ""], 24)
    if chip then
        chip.LayoutOrder = 1
    end
    local name = Instance.new("TextLabel")
    name.Name = "PlayerName"
    name.LayoutOrder = 2
    name.BackgroundTransparency = 1
    name.Font = Enum.Font.GothamBlack
    name.Text = player.DisplayName
    name.TextSize = 20
    name.TextColor3 = Color3.new(1, 1, 1)
    name.Size = UDim2.fromOffset(0, 30)
    name.AutomaticSize = Enum.AutomaticSize.X
    name.Parent = row
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1.6
    stroke.Color = Color3.fromRGB(10, 10, 14)
    stroke.Parent = name
    billboard.Parent = tagFolder
    tagGuis[player] = billboard
end

local function watchPlayer(player)
    if player == Players.LocalPlayer then
        return -- your own name is not drawn over your head
    end
    player.CharacterAdded:Connect(function(character)
        character:WaitForChild("Head", 10)
        buildNametag(player)
    end)
    player:GetAttributeChangedSignal("Nametag"):Connect(function()
        buildNametag(player)
    end)
    if player.Character then
        task.spawn(buildNametag, player)
    end
end

-- UI theme ----------------------------------------------------------------------------------

local baseTheme = {}
local currentTheme = "ThemeClassic"

local function swap(object, property, map)
    local color = object[property]
    local to = map[color:ToHex()]
    if to then
        object[property] = to
    end
end

local function recolor(root, map)
    for _, object in root:GetDescendants() do
        if object:IsA("GuiObject") then
            swap(object, "BackgroundColor3", map)
            if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
                swap(object, "TextColor3", map)
            elseif object:IsA("ImageLabel") or object:IsA("ImageButton") then
                swap(object, "ImageColor3", map)
            elseif object:IsA("ScrollingFrame") then
                swap(object, "ScrollBarImageColor3", map)
            end
        elseif object:IsA("UIStroke") then
            swap(object, "Color", map)
        end
    end
end

function CosmeticsController.applyTheme(id)
    local theme = Gear.byId[id or ""]
    if not theme or theme.Slot ~= "Theme" then
        theme = Gear.byId.ThemeClassic
    end
    if theme.Id == currentTheme then
        return
    end
    currentTheme = theme.Id
    local T = Ui.Theme
    local target = {}
    for _, key in THEME_KEYS do
        target[key] = theme.Colors[key] or baseTheme[key]
    end
    if theme.Colors.Accent then
        target.Amber = theme.Colors.Accent
        target.AmberBg = theme.Colors.Accent:Lerp(Color3.new(0, 0, 0), 0.74)
    end
    local map = {}
    for _, key in THEME_KEYS do
        if T[key] ~= target[key] then
            map[T[key]:ToHex()] = target[key]
        end
    end
    for _, key in THEME_KEYS do
        T[key] = target[key]
    end
    local ok, computerUi = pcall(require, Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
    if ok then
        computerUi.Accent = T.Accent
    end
    if next(map) then
        recolor(Players.LocalPlayer:WaitForChild("PlayerGui"), map)
    end
end

-- Rare cars ---------------------------------------------------------------------------------

-- Only what is near the camera animates every frame; far tags / parts are left as they are
-- (a far tag is tiny or out of view, far rainbow paint is updated a few times a second).
local NEAR = 260
local farTick = 0

local function animateRarity(now)
    local camera = workspace.CurrentCamera
    local eye = camera and camera.CFrame.Position or Vector3.zero
    farTick += 1
    local doFar = farTick % 8 == 0
    for _, tag in CollectionService:GetTagged("RarityTag") do
        -- a tag stays hidden until its car gets a correct ticket: nothing to animate
        if not tag.Enabled then
            continue
        end
        local tier = Rarity.byId[tag:GetAttribute("Rarity") or ""]
        local card = tag:FindFirstChild("Card")
        local adornee = tag.Parent
        if not tier or not card or not adornee or not adornee:IsA("BasePart") then
            continue
        end
        if (adornee.Position - eye).Magnitude > NEAR and not doFar then
            continue
        end
        local name = card:FindFirstChild("RarityName")
        local stroke = card:FindFirstChildOfClass("UIStroke")
        local strokeGradient = stroke and stroke:FindFirstChild("StrokeGradient")
        if tier.Index >= 4 and strokeGradient then
            strokeGradient.Rotation = (now * 140) % 360
        end
        local nameGradient = name and name:FindFirstChild("NameGradient")
        if tier.Rainbow and nameGradient then
            local points = {}
            for i = 0, 5 do
                table.insert(points, ColorSequenceKeypoint.new(i / 5, Color3.fromHSV((now * 0.3 + i / 8) % 1, 0.7, 1)))
            end
            nameGradient.Color = ColorSequence.new(points)
        elseif tier.Index >= 3 and nameGradient then
            nameGradient.Offset = Vector2.new(0, math.sin(now * 3) * 0.25)
        end
        if tier.Index >= 5 then
            local scale = card:FindFirstChildOfClass("UIScale")
            if not scale then
                scale = Instance.new("UIScale")
                scale.Parent = card
            end
            scale.Scale = 1 + math.sin(now * 4) * 0.05
        end
    end
    for _, part in CollectionService:GetTagged("RarityRainbow") do
        if part:IsA("BasePart") and (doFar or (part.Position - eye).Magnitude <= NEAR) then
            local color = Color3.fromHSV((now * 0.18 + (part:GetAttribute("HueOffset") or 0)) % 1, 0.8, 1)
            part.Color = color
            for _, light in part:GetChildren() do
                if light:IsA("Light") then
                    light.Color = color
                end
            end
        end
    end
end

-- The rarity tag of a correctly ticketed car pops up: grows in with a bounce, chimes (higher
-- for rarer cars) and, from Ultra Rare up, throws sparkles in the rarity's colours.
local function celebrate(tag)
    local tier = Rarity.byId[tag:GetAttribute("Rarity") or ""]
    local body = tag.Parent
    if not tier or not body or not body:IsA("BasePart") then
        return
    end
    local full = tag:GetAttribute("FullSize") or tag.Size
    tag:SetAttribute("FullSize", full)
    tag.Size = UDim2.fromOffset(full.X.Offset * 0.2, full.Y.Offset * 0.2)
    TweenService:Create(tag, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = full }):Play()

    local camera = workspace.CurrentCamera
    local near = camera and (camera.CFrame.Position - body.Position).Magnitude <= CELEBRATE_HEAR
    if not near then
        return
    end
    Sfx.playPitched("Success", 0.9 + tier.Index * 0.06)
    if tier.Index >= 4 then
        local burst = Instance.new("ParticleEmitter")
        burst.Name = "RarityBurst"
        burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        burst.Color = Rarity.gradient(tier)
        burst.LightEmission = 1
        burst.Enabled = false
        burst.Lifetime = NumberRange.new(0.6, 1.2)
        burst.Speed = NumberRange.new(8, 16)
        burst.SpreadAngle = Vector2.new(180, 180)
        burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
        burst.Parent = body
        burst:Emit(18 + tier.Index * 4)
        task.delay(2, function()
            burst:Destroy()
        end)
    end
end

local function watchRarityTag(tag)
    if not tag:IsA("BillboardGui") then
        return
    end
    tag:GetPropertyChangedSignal("Enabled"):Connect(function()
        if tag.Enabled then
            celebrate(tag)
        end
    end)
end

function CosmeticsController.start()
    local player = Players.LocalPlayer
    CollectionService:GetInstanceAddedSignal("RarityTag"):Connect(watchRarityTag)
    for _, tag in CollectionService:GetTagged("RarityTag") do
        watchRarityTag(tag)
    end
    for _, key in THEME_KEYS do
        baseTheme[key] = Ui.Theme[key]
    end
    tagFolder = Instance.new("Folder")
    tagFolder.Name = "Nametags"
    tagFolder.Parent = player:WaitForChild("PlayerGui")
    for _, other in Players:GetPlayers() do
        watchPlayer(other)
    end
    Players.PlayerAdded:Connect(watchPlayer)
    Players.PlayerRemoving:Connect(function(other)
        if tagGuis[other] then
            tagGuis[other]:Destroy()
            tagGuis[other] = nil
        end
    end)

    ClientState.observe("Equipped", function(equipped)
        if type(equipped) == "table" then
            CosmeticsController.applyTheme(equipped.Theme)
        end
    end)

    local last = 0
    RunService.RenderStepped:Connect(FrameBudget.wrap("Cosmetics", function()
        local now = os.clock()
        if now - last < 1 / 30 then
            return
        end
        last = now
        animateRarity(now)
    end))
end

return CosmeticsController
