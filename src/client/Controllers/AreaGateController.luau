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
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CityAreas = require(Shared:WaitForChild("CityAreas"))
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))

local Util = script.Parent.Parent:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))

local L = Locale.get
local HEIGHT = 46
local Y = 284
local RED = Color3.fromRGB(255, 70, 60)
local SHOW_DISTANCE = 11 -- studs (1 stud = 0.28 m: about 3 m)
local FULL_DISTANCE = 5 -- fully visible this close
local LINE_Y = 284.4 -- just above the kerb / pavement
local LINE_DISTANCE = 90 -- the lock icon over a border line shows from this far

local AreaGateController = {}

local areaById = {}
for _, area in Config.Company.Areas do
    areaById[area.Id] = area
end

local folder = nil
local lastKey = nil

local function build(unlocked)
    if folder then
        folder:Destroy()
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
            wall.CanTouch = false
            wall.CastShadow = false
            wall.Material = Enum.Material.ForceField
            wall.Color = RED
            wall.Transparency = 1 -- hidden until the player is near (see start)
            wall:SetAttribute("From", from)
            wall:SetAttribute("To", to)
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
    RunService.Heartbeat:Connect(function(dt)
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
            wall.Transparency = 1 - alpha * (1 - shimmer)
            local sign = wall:FindFirstChildOfClass("BillboardGui")
            if sign then
                sign.Enabled = alpha > 0.2
            end
        end
    end)
end

return AreaGateController
