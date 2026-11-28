--!nonstrict
--[[
    AreaGateController - glowing walls round the areas this player's company has not opened
    yet, with a sign saying what opens them. Rebuilt when the company's opened areas change
    (ClientState Company.UnlockedAreas). The walls stand on the kerb of the closed side
    (CityAreas.gateWalls), so border streets stay drivable. The server enforces the same
    rule (AreaGateService, CityAreas.allowedAt).

    The walls are invisible (but solid) until the player comes within SHOW_DISTANCE of one
    (about 3 m): then that wall and its sign fade in, and fade out again when they walk away.
    So the border can be seen from further away, a faint red line runs along the ground under
    every wall, with a small lock icon over the middle of the longer ones (LINE_DISTANCE).

    Running (or driving) into a wall flashes it, plays the error sound and says in the
    notification bar what opens the area. When the company opens an area, its old walls turn
    green and sink into the ground in a burst of sparkles, with a big "{area} is open!" card.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityAreas = require(Shared:WaitForChild("CityAreas"))
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local L, K = Locale.get, Locale.token
local HEIGHT = 46
local Y = 284
local RED = Color3.fromRGB(255, 70, 60)
local SHOW_DISTANCE = 11 -- studs (1 stud = 0.28 m: about 3 m)
local FULL_DISTANCE = 5 -- fully visible this close
local LINE_Y = 284.4 -- just above the kerb / pavement
local LINE_DISTANCE = 90 -- the lock icon over a border line shows from this far
local GREEN = Color3.fromRGB(80, 230, 120)
local BUMP_COOLDOWN = 3 -- seconds between two "closed" messages
local FLASH_SECONDS = 0.6
local OPEN_SECONDS = 1.8 -- an opened area's walls sink away this long

local AreaGateController = {}

local areaById = {}
for _, area in Config.Company.Areas do
    areaById[area.Id] = area
end

local folder = nil
local lastKey = nil
local lastUnlocked = nil -- the opened areas at the last build (nil before the first)
local lastBump = 0

-- Is `hit` part of the local player's character or of the vehicle they sit in?
local function isMine(hit)
    local character = Players.LocalPlayer.Character
    if not character then
        return false
    end
    if hit:IsDescendantOf(character) then
        return true
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local seat = humanoid and humanoid.SeatPart
    local vehicle = seat and seat:FindFirstAncestorWhichIsA("Model")
    return vehicle ~= nil and vehicle ~= Workspace and hit:IsDescendantOf(vehicle)
end

-- Ran into a closed area's wall: flash it, buzz and say what opens it.
local function bump(wall, locked)
    local now = os.clock()
    wall:SetAttribute("FlashUntil", now + FLASH_SECONDS)
    if now - lastBump < BUMP_COOLDOWN then
        return
    end
    lastBump = now
    Sfx.play("Error")
    local area = areaById[locked]
    UiBus.call("Notify", K("gate.locked", { area = K("area." .. locked), level = area and area.UnlockLevel or 1 }), {
        Icon = "\u{1F512}",
        Tone = "bad",
        Quiet = true, -- the error sound already played
    })
end

-- Big card in the middle of the screen: "{area} is open!".
local function openedCard(areaId)
    local player = Players.LocalPlayer
    local gui = Ui.new("ScreenGui", {
        Name = "AreaOpened",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 140,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local card = Ui.new("CanvasGroup", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.4),
        Size = UDim2.fromOffset(720, 120),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        Parent = gui,
    })
    local scale = Ui.new("UIScale", { Scale = 0.6, Parent = card })
    local viewport = Workspace.CurrentCamera.ViewportSize
    local fitScale = math.clamp(math.min(viewport.X / 760, viewport.Y / 380), 0.45, 1.2)
    local head = Ui.text(card, K("gate.opened", { area = K("area." .. areaId) }), 54, {
        Size = UDim2.new(1, 0, 0, 64),
        Font = Enum.Font.FredokaOne,
        TextColor3 = GREEN,
        TextStrokeTransparency = 0.2,
        TextStrokeColor3 = Color3.fromRGB(10, 12, 20),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(head)
    local sub = Ui.text(card, K("gate.opened_sub"), 20, {
        Position = UDim2.fromOffset(0, 70),
        Size = UDim2.new(1, 0, 0, 28),
        Font = Enum.Font.GothamBold,
        TextStrokeTransparency = 0.3,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(sub)
    Anim.tween(card, 0.25, { GroupTransparency = 0 })
    Anim.tween(scale, 0.5, { Scale = fitScale }, Enum.EasingStyle.Back)
    task.delay(3.4, function()
        Anim.tween(card, 0.4, { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.34) })
        task.wait(0.45)
        gui:Destroy()
    end)
end

-- The walls of a just-opened area turn green, sparkle and sink into the ground.
local function dissolve(walls)
    if #walls == 0 then
        return
    end
    local holder = Instance.new("Folder")
    holder.Name = "AreaGatesOpening"
    holder.Parent = Workspace
    local info = TweenInfo.new(OPEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    for _, wall in walls do
        wall.CanCollide = false
        wall.CanTouch = false
        wall.Color = GREEN
        wall.Transparency = 0.25
        wall.Parent = holder
        for _, child in wall:GetDescendants() do
            if child:IsA("BillboardGui") then
                child.Enabled = false
            elseif child:IsA("BasePart") then
                child.Color = GREEN
            end
        end
        local sparkles = Instance.new("ParticleEmitter")
        sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        sparkles.Color = ColorSequence.new(GREEN, Color3.fromRGB(255, 240, 140))
        sparkles.LightEmission = 1
        sparkles.Size = NumberSequence.new(1.4, 0)
        sparkles.Lifetime = NumberRange.new(0.8, 1.4)
        sparkles.Speed = NumberRange.new(4, 10)
        sparkles.SpreadAngle = Vector2.new(30, 30)
        sparkles.EmissionDirection = Enum.NormalId.Top
        sparkles.Rate = 0
        sparkles.Parent = wall
        sparkles:Emit(math.clamp(math.floor(wall.Size.Z / 4), 6, 40))
        TweenService:Create(wall, info, {
            Transparency = 1,
            CFrame = wall.CFrame - Vector3.new(0, HEIGHT, 0),
        }):Play()
        local line = wall:FindFirstChild("GateLine")
        if line then
            line.Parent = holder -- stays on the ground while the wall sinks
            TweenService:Create(line, info, { Transparency = 1 }):Play()
        end
    end
    task.delay(OPEN_SECONDS + 1.5, function()
        holder:Destroy()
    end)
end

local function build(unlocked)
    -- areas opened since the last build: their walls go out with an effect
    local opened = {}
    if lastUnlocked then
        for id in unlocked do
            if not lastUnlocked[id] then
                table.insert(opened, id)
            end
        end
    end
    lastUnlocked = table.clone(unlocked)
    local leaving = {}
    if folder then
        for _, id in opened do
            for _, wall in folder:GetChildren() do
                if wall:GetAttribute("Locked") == id then
                    table.insert(leaving, wall)
                end
            end
        end
        for _, wall in leaving do
            wall.Parent = nil
        end
        folder:Destroy()
    end
    dissolve(leaving)
    if #opened > 0 then
        Sfx.play("LevelUp")
        for _, id in opened do
            openedCard(id)
            UiBus.call("Notify", K("gate.opened", { area = K("area." .. id) }), { Icon = "\u{1F513}", Tone = "good", Quiet = true })
        end
    end
    folder = Instance.new("Folder")
    folder.Name = "AreaGates"
    for _, gate in CityAreas.gateWalls(unlocked) do
        local locked = gate.Locked
        local from, to = gate.From, gate.To
        local length = (to - from).Magnitude
        if length > 1 then
            local middle = (from + to) / 2
            local wall = Instance.new("Part")
            wall.Name = "Gate_" .. locked
            wall.Anchored = true
            wall.CanCollide = true
            wall.CanTouch = true -- bump feedback (Touched fires here for our own character)
            wall.CastShadow = false
            wall.Material = Enum.Material.ForceField
            wall.Color = RED
            wall.Transparency = 1 -- hidden until the player is near (see start)
            wall:SetAttribute("From", from)
            wall:SetAttribute("To", to)
            wall:SetAttribute("Locked", locked)
            wall.Touched:Connect(function(hit)
                if isMine(hit) then
                    bump(wall, locked)
                end
            end)
            wall.Size = Vector3.new(1.2, HEIGHT, length)
            wall.CFrame = CFrame.lookAt(Vector3.new(middle.X, Y + HEIGHT / 2, middle.Z), Vector3.new(to.X, Y + HEIGHT / 2, to.Z)) * CFrame.Angles(0, 0, 0)
            -- lookAt points -Z along the segment; the wall is long on its Z axis
            wall.Parent = folder
            -- always-visible ground line (a child of the wall: the fade loop only touches walls)
            local line = Instance.new("Part")
            line.Name = "GateLine"
            line.Anchored = true
            line.CanCollide = false
            line.CanTouch = false
            line.CanQuery = false
            line.CastShadow = false
            line.Material = Enum.Material.Neon
            line.Color = RED
            line.Transparency = 0.45
            line.Size = Vector3.new(0.5, 0.05, length)
            line.CFrame = CFrame.lookAt(Vector3.new(middle.X, LINE_Y, middle.Z), Vector3.new(to.X, LINE_Y, to.Z))
            line.Parent = wall
            if length > 60 then
                local icon = Instance.new("BillboardGui")
                icon.Name = "LockIcon"
                icon.Size = UDim2.fromOffset(34, 34)
                icon.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
                icon.MaxDistance = LINE_DISTANCE
                icon.LightInfluence = 0
                icon.Adornee = line
                icon.Parent = line
                local glyph = Instance.new("TextLabel")
                glyph.BackgroundTransparency = 1
                glyph.Size = UDim2.fromScale(1, 1)
                glyph.TextScaled = true
                glyph.Text = "\u{1F512}"
                glyph.Parent = icon
            end
            local sign = Instance.new("BillboardGui")
            sign.Size = UDim2.fromOffset(280, 74)
            sign.StudsOffsetWorldSpace = Vector3.new(0, -HEIGHT / 2 + 9, 0)
            sign.MaxDistance = 140
            sign.LightInfluence = 0
            sign.Enabled = false
            sign.Adornee = wall
            sign.Parent = wall
            local title = Instance.new("TextLabel")
            title.BackgroundTransparency = 1
            title.Size = UDim2.fromScale(1, 0.55)
            title.Font = Enum.Font.GothamBlack
            title.TextScaled = true
            title.TextColor3 = Color3.new(1, 1, 1)
            title.TextStrokeTransparency = 0.2
            title.Text = "\u{1F512} " .. L("area." .. locked)
            title.Parent = sign
            local sub = title:Clone()
            sub.Position = UDim2.fromScale(0, 0.58)
            sub.Size = UDim2.fromScale(1, 0.4)
            sub.TextColor3 = Color3.fromRGB(255, 214, 60)
            local area = areaById[locked]
            sub.Text = L("gate.sign", { level = area and area.UnlockLevel or 1 })
            sub.Parent = sign
        end
    end
    folder.Parent = Workspace
end

local function sync()
    local company = ClientState.get("Company")
    local unlocked = company and company.UnlockedAreas
    if not unlocked then
        return
    end
    local ids = {}
    for id in unlocked do
        table.insert(ids, id)
    end
    table.sort(ids)
    local key = table.concat(ids, ",")
    if key == lastKey then
        return
    end
    lastKey = key
    build(unlocked)
end

function AreaGateController.start()
    ClientState.observe("Company", sync)
    -- a wall shows (and shimmers) only while the player is close to it
    local player = Players.LocalPlayer
    local t = 0
    local sinceUpdate = 0
    RunService.Heartbeat:Connect(FrameBudget.wrap("AreaGate", function(dt)
        t += dt
        sinceUpdate += dt
        -- 12 updates a second is smooth enough for a fade and keeps the frame free
        if not folder or sinceUpdate < 1 / 12 then
            return
        end
        sinceUpdate = 0
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local here = root and root.Position
        for _, wall in folder:GetChildren() do
            local from, to = wall:GetAttribute("From"), wall:GetAttribute("To")
            local alpha = 0
            if here and from and to then
                -- distance on the ground from the player to the wall's line
                local a = Vector2.new(from.X, from.Z)
                local b = Vector2.new(to.X, to.Z)
                local p = Vector2.new(here.X, here.Z)
                local ab = b - a
                local s = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
                local distance = (p - (a + ab * s)).Magnitude
                alpha = math.clamp((SHOW_DISTANCE - distance) / (SHOW_DISTANCE - FULL_DISTANCE), 0, 1)
            end
            local shimmer = 0.1 + (math.sin(t * 2) + 1) * 0.08
            -- just bumped into: fully lit for a moment
            local flash = (wall:GetAttribute("FlashUntil") or 0) - os.clock()
            if flash > 0 then
                alpha = 1
                shimmer = 0
            end
            wall.Transparency = 1 - alpha * (1 - shimmer)
            local sign = wall:FindFirstChildOfClass("BillboardGui")
            if sign then
                sign.Enabled = alpha > 0.2
            end
        end
    end))
end

return AreaGateController
