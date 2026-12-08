--!nonstrict
--[[
    PlotService - gives every player one of the six HQ Park plots (Shared/PlotLayout) and
    shows each company to everybody:

      * player attribute "Plot" = the player's own plot (set the moment they join)
      * Workspace.Map.HQPark.Plot_<i> attributes Owner, OwnerName, Level, CompanyName, HQ,
        Upgrades (JSON) - every client draws the other players' offices from these
      * the lot sign shows the company name ("FREE PLOT" when nobody owns it)
      * players (re)spawn on the pavement in front of their office door
      * the computer desk (Plot_<i>.CompanyOffice, a Studio model) stands where the owner put
        it in build mode (hq.Computer, HQLayout.computerSpot)
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local HQCatalog = require(Shared.HQCatalog)
local HQLayout = require(Shared.HQLayout)
local Locale = require(Shared.Locale)
local PlotLayout = require(Shared.PlotLayout)

local DataService = require(script.Parent.DataService)
local MovementGuard = require(script.Parent.MovementGuard)
local GameEvents = require(script.Parent.Parent.GameEvents)

local PlotService = {}

-- Same reasoning as DataService's lock-kick message: the player's language isn't known
-- yet at this point in the join, so this falls back to the default language.
local SERVER_FULL_MESSAGE = Locale.get("kick.serverFull")

local owners = {} -- [plotIndex] = Player
local dirty = {} -- [player] = true
local desks = {} -- [plotIndex] = the computer desk model (only on plots someone owns)
local deskOffsets = {} -- [plotIndex] = the desk model's pivot seen from its footprint's centre
local deskStore = nil

local function plotModel(index)
    local park = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("HQPark")
    return park and park:FindFirstChild("Plot_" .. index)
end

local function signLabel(index)
    local model = plotModel(index)
    local sign = model and model:FindFirstChild("Lot") and model.Lot:FindFirstChild("Sign")
    return sign and sign:FindFirstChildWhichIsA("TextLabel", true)
end

local function ownerTag(index)
    local model = plotModel(index)
    local sign = model and model:FindFirstChild("Lot") and model.Lot:FindFirstChild("Sign")
    if not sign then
        return nil
    end
    local gui = sign:FindFirstChild("OwnerTag")
    if not gui then
        -- owner name + level over the lot sign: only within about 2 m of the sign, so the
        -- park is not full of name tags (NearBillboard, client ProximityController; the
        -- server only says whether the plot has an owner with the attribute Active)
        gui = Instance.new("BillboardGui")
        gui.Name = "OwnerTag"
        gui.Size = UDim2.fromOffset(260, 70)
        gui.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
        gui.MaxDistance = 120
        gui.LightInfluence = 0
        gui.Enabled = false
        gui:SetAttribute("Active", false)
        gui:SetAttribute("NearDistance", 7) -- studs from the sign (1 stud = 0.28 m)
        CollectionService:AddTag(gui, "NearBillboard")
        gui.Parent = sign
        local name = Instance.new("TextLabel")
        name.Name = "Title"
        name.BackgroundTransparency = 1
        name.Size = UDim2.new(1, 0, 0.55, 0)
        name.Font = Enum.Font.GothamBlack
        name.TextScaled = true
        name.TextColor3 = Color3.new(1, 1, 1)
        name.TextStrokeTransparency = 0.3
        name.Parent = gui
        local sub = name:Clone()
        sub.Name = "Sub"
        sub.Position = UDim2.fromScale(0, 0.58)
        sub.Size = UDim2.new(1, 0, 0.4, 0)
        sub.TextColor3 = Color3.fromRGB(255, 214, 60)
        sub.Parent = gui
    end
    return gui
end

-- The computer desk stands only in offices someone owns (an empty lot stays empty).
local function showDesk(index, visible)
    local model = plotModel(index)
    if not model then
        return
    end
    if not desks[index] then
        desks[index] = model:FindFirstChild("CompanyOffice")
        local desk = desks[index]
        if desk then
            -- Measured once, while the Studio desk still stands on its default spot. The client's
            -- build-mode ghost reads it from the attribute.
            local zone = HQCatalog.ComputerZone
            local home = PlotLayout.transform(index) * HQLayout.worldCFrame(HQCatalog.ComputerItem, zone.X, zone.Z, 0, 1)
            deskOffsets[index] = home:ToObjectSpace(desk:GetPivot())
            desk:SetAttribute("PivotOffset", deskOffsets[index])
        end
    end
    local desk = desks[index]
    if desk then
        desk.Parent = if visible then model else deskStore
    end
end

local function publish(player)
    local index = player:GetAttribute("Plot")
    local model = index and plotModel(index)
    local data = DataService.get(player)
    if not model or not data then
        return
    end
    showDesk(index, true)
    local hq = data.HQ or {}
    local desk = desks[index]
    if desk and deskOffsets[index] then
        local x, z, r = HQLayout.computerSpot(hq)
        local target = PlotLayout.transform(index) * HQLayout.worldCFrame(HQCatalog.ComputerItem, x, z, r, 1) * deskOffsets[index]
        local now = desk:GetPivot()
        if (now.Position - target.Position).Magnitude > 0.01 or now.LookVector:Dot(target.LookVector) < 0.999 then
            desk:PivotTo(target)
        end
    end
    local state = { Layout = hq.Layout, Style = hq.Style, Items = hq.Items, Computer = hq.Computer }
    model:SetAttribute("Owner", player.UserId)
    model:SetAttribute("OwnerName", player.DisplayName)
    model:SetAttribute("Level", data.Level or 1)
    model:SetAttribute("CompanyName", data.Company and data.Company.Name or "")
    model:SetAttribute("HQ", HttpService:JSONEncode(state))
    model:SetAttribute("Upgrades", HttpService:JSONEncode(data.Upgrades or {}))
    local label = signLabel(index)
    if label then
        label.Text = string.upper(data.Company and data.Company.Name or player.DisplayName)
    end
    local tag = ownerTag(index)
    if tag then
        tag.Title.Text = player.DisplayName
        tag.Sub.Text = Locale.get("plot.owner_level", { level = data.Level or 1 })
        tag:SetAttribute("Active", true)
    end
end

local function clear(index)
    showDesk(index, false)
    local model = plotModel(index)
    if model then
        for _, key in { "Owner", "OwnerName", "Level", "CompanyName", "HQ", "Upgrades" } do
            model:SetAttribute(key, nil)
        end
    end
    local label = signLabel(index)
    if label then
        label.Text = Locale.get("plot.free")
    end
    local tag = ownerTag(index)
    if tag then
        tag:SetAttribute("Active", false)
    end
end

function PlotService.ownerOf(index)
    return owners[index]
end

function PlotService.plotOf(player)
    return player:GetAttribute("Plot")
end

-- Spawn point for a player: the office they work in (own, or the party owner's).
function PlotService.spawnFor(player)
    local index = PlotLayout.hqPlotOf(player)
    return if index then PlotLayout.spawnCFrame(index) else nil
end

function PlotService.teleportHome(player)
    local character = player.Character
    local cframe = PlotService.spawnFor(player)
    if character and cframe then
        MovementGuard.allow(player)
        character:PivotTo(cframe)
    end
end

local function assign(player)
    if player:GetAttribute("Plot") then
        return
    end
    for index = 1, PlotLayout.Count do
        if not owners[index] then
            owners[index] = player
            player:SetAttribute("Plot", index)
            return
        end
    end
    -- Should only happen if Max Players (Studio place setting) allows more players than
    -- PlotLayout.Count * (1 + Config.Party.MaxMembers) onto one server. Kick instead of
    -- leaving the player stuck with no office: rejoining sends them through matchmaking
    -- again, which should land them on a server with room.
    warn("[PlotService] no free plot for " .. player.Name .. " (more players than plots)")
    player:Kick(SERVER_FULL_MESSAGE)
end

local function onCharacter(player, character)
    task.defer(function()
        local root = character:WaitForChild("HumanoidRootPart", 10)
        if root and character.Parent then
            PlotService.teleportHome(player)
        end
    end)
end

-- After the player's data has loaded.
function PlotService.setup(player)
    publish(player)
end

function PlotService.markDirty(player)
    dirty[player] = true
end

function PlotService.start()
    deskStore = Instance.new("Folder")
    deskStore.Name = "UnusedPlotDesks"
    deskStore.Parent = game:GetService("ServerStorage")
    for index = 1, PlotLayout.Count do
        clear(index)
    end
    local function added(player)
        assign(player)
        player.CharacterAdded:Connect(function(character)
            onCharacter(player, character)
        end)
        if player.Character then
            onCharacter(player, player.Character)
        end
    end
    Players.PlayerAdded:Connect(added)
    for _, player in Players:GetPlayers() do
        task.spawn(added, player)
    end
    Players.PlayerRemoving:Connect(function(player)
        local index = player:GetAttribute("Plot")
        if index and owners[index] == player then
            owners[index] = nil
            clear(index)
        end
        dirty[player] = nil
    end)
    for _, event in { "HQChanged", "ProgressChanged", "UpgradesChanged", "CompanyChanged" } do
        GameEvents.on(event, function(player)
            if typeof(player) == "Instance" and player:IsA("Player") then
                dirty[player] = true
            end
        end)
    end
    task.spawn(function()
        while true do
            task.wait(0.5)
            for player in dirty do
                dirty[player] = nil
                if player.Parent then
                    publish(player)
                end
            end
        end
    end)
end

return PlotService
