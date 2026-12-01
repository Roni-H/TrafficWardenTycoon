--!nonstrict
--[[
    DriverRig - a car's driver, a civilian in random everyday clothes (DriverController).
    A standard R6 rig like the staff wardens: Roblox's own walk / idle animations, the root
    anchored and moved by CFrame, nothing collides. Drawn only on this client.

        local rig = DriverRig.build()      -- { Model, Parts }
        rig:place(baseCFrame)              -- feet on the ground, facing LookVector
        rig:loadTracks() / rig:setWalking(walking, speed)
        rig:wave() / rig:sulk() / rig:say(text or token, seconds)
        rig:fadeOut(seconds)               -- then destroys itself
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local DriverRig = {}
DriverRig.__index = DriverRig

local ANIM_WALK = "rbxassetid://180426354"
local ANIM_IDLE = "rbxassetid://180435571"

local SKIN = { Color3.fromRGB(255, 204, 153), Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105), Color3.fromRGB(160, 110, 80), Color3.fromRGB(110, 74, 52) }
local SHIRTS = {
    Color3.fromRGB(220, 60, 60), Color3.fromRGB(60, 130, 220), Color3.fromRGB(70, 170, 90), Color3.fromRGB(240, 170, 40),
    Color3.fromRGB(150, 80, 200), Color3.fromRGB(240, 240, 240), Color3.fromRGB(40, 40, 46), Color3.fromRGB(230, 110, 160),
}
local PANTS = { Color3.fromRGB(40, 60, 110), Color3.fromRGB(30, 30, 34), Color3.fromRGB(110, 90, 70), Color3.fromRGB(90, 96, 104) }
local HAIR = { Color3.fromRGB(30, 22, 16), Color3.fromRGB(90, 56, 30), Color3.fromRGB(200, 160, 80), Color3.fromRGB(150, 40, 30), Color3.fromRGB(180, 180, 180) }

local HALF = math.pi / 2
local RIGHT_SHOULDER_C0 = CFrame.new(1, 0.5, 0) * CFrame.Angles(0, HALF, 0)
local LEFT_SHOULDER_C0 = CFrame.new(-1, 0.5, 0) * CFrame.Angles(0, -HALF, 0)

local function pick(list)
    return list[math.random(#list)]
end

local function part(model, name, size, color, material)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Anchored = false
    p.Massless = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Parent = model
    return p
end

local function motor(name, part0, part1, c0, c1)
    local joint = Instance.new("Motor6D")
    joint.Name = name
    joint.Part0 = part0
    joint.Part1 = part1
    joint.C0 = c0
    joint.C1 = c1
    joint.Parent = part0
    return joint
end

local function weld(part0, part1, c0)
    local joint = Instance.new("Weld")
    joint.Part0 = part0
    joint.Part1 = part1
    joint.C0 = c0
    joint.Parent = part1
    return joint
end

local function tween(object, seconds, goal, style)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

function DriverRig.build()
    local model = Instance.new("Model")
    model.Name = "Driver"
    local skin, shirt, pants = pick(SKIN), pick(SHIRTS), pick(PANTS)
    local parts = {}
    parts.Root = part(model, "HumanoidRootPart", Vector3.new(2, 2, 1), shirt)
    parts.Root.Anchored = true
    parts.Root.Transparency = 1
    parts.Torso = part(model, "Torso", Vector3.new(2, 2, 1), shirt, Enum.Material.Fabric)
    parts.Head = part(model, "Head", Vector3.new(2, 1, 1), skin)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Head
    mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
    mesh.Parent = parts.Head
    local face = Instance.new("Decal")
    face.Name = "face"
    face.Texture = "rbxasset://textures/face.png"
    face.Parent = parts.Head
    parts.LArm = part(model, "Left Arm", Vector3.new(1, 2, 1), shirt, Enum.Material.Fabric)
    parts.RArm = part(model, "Right Arm", Vector3.new(1, 2, 1), shirt, Enum.Material.Fabric)
    parts.LLeg = part(model, "Left Leg", Vector3.new(1, 2, 1), pants, Enum.Material.Fabric)
    parts.RLeg = part(model, "Right Leg", Vector3.new(1, 2, 1), pants, Enum.Material.Fabric)

    motor("RootJoint", parts.Root, parts.Torso, CFrame.Angles(-HALF, 0, math.pi), CFrame.Angles(-HALF, 0, math.pi))
    motor("Neck", parts.Torso, parts.Head, CFrame.new(0, 1, 0) * CFrame.Angles(-HALF, 0, math.pi), CFrame.new(0, -0.5, 0) * CFrame.Angles(-HALF, 0, math.pi))
    parts.RightShoulder = motor("Right Shoulder", parts.Torso, parts.RArm, RIGHT_SHOULDER_C0, CFrame.new(-0.5, 0.5, 0) * CFrame.Angles(0, HALF, 0))
    parts.LeftShoulder = motor("Left Shoulder", parts.Torso, parts.LArm, LEFT_SHOULDER_C0, CFrame.new(0.5, 0.5, 0) * CFrame.Angles(0, -HALF, 0))
    motor("Right Hip", parts.Torso, parts.RLeg, CFrame.new(1, -1, 0) * CFrame.Angles(0, HALF, 0), CFrame.new(0.5, 1, 0) * CFrame.Angles(0, HALF, 0))
    motor("Left Hip", parts.Torso, parts.LLeg, CFrame.new(-1, -1, 0) * CFrame.Angles(0, -HALF, 0), CFrame.new(-0.5, 1, 0) * CFrame.Angles(0, -HALF, 0))

    for _, arm in { parts.LArm, parts.RArm } do
        weld(arm, part(model, "Hand", Vector3.new(1.02, 0.4, 1.02), skin), CFrame.new(0, -0.81, 0))
    end
    -- hair (a cap of colour on top), sometimes a pair of sunglasses
    weld(parts.Head, part(model, "Hair", Vector3.new(1.3, 0.35, 1.3), pick(HAIR), Enum.Material.Fabric), CFrame.new(0, 0.55, 0.08))
    if math.random() < 0.35 then
        weld(parts.Head, part(model, "Shades", Vector3.new(1.05, 0.22, 0.1), Color3.fromRGB(16, 16, 20), Enum.Material.Glass), CFrame.new(0, 0.18, -0.6))
    end
    -- car keys in the right hand
    weld(parts.RArm, part(model, "Keys", Vector3.new(0.3, 0.4, 0.1), Color3.fromRGB(200, 200, 210), Enum.Material.Metal), CFrame.new(0, -1.2, -0.3))

    local humanoid = Instance.new("Humanoid")
    humanoid.RigType = Enum.HumanoidRigType.R6
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
    humanoid.EvaluateStateMachine = false
    humanoid.Parent = model
    parts.Animator = Instance.new("Animator")
    parts.Animator.Parent = humanoid
    model.PrimaryPart = parts.Root

    -- speech bubble over the head
    local tag = Instance.new("BillboardGui")
    tag.Name = "Speech"
    tag.Size = UDim2.fromOffset(220, 46)
    tag.StudsOffset = Vector3.new(0, 3.2, 0)
    tag.MaxDistance = 90
    tag.AlwaysOnTop = true
    tag.LightInfluence = 0
    tag.Adornee = parts.Head
    tag.Enabled = false
    tag.Parent = model
    local bubble = Instance.new("TextLabel")
    bubble.AnchorPoint = Vector2.new(0.5, 1)
    bubble.Position = UDim2.fromScale(0.5, 1)
    bubble.Size = UDim2.fromOffset(0, 34)
    bubble.AutomaticSize = Enum.AutomaticSize.X
    bubble.BackgroundColor3 = Color3.new(1, 1, 1)
    bubble.Font = Enum.Font.FredokaOne
    bubble.TextSize = 20
    bubble.TextColor3 = Color3.fromRGB(28, 30, 40)
    bubble.Text = ""
    bubble.Parent = tag
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = bubble
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 12)
    padding.PaddingRight = UDim.new(0, 12)
    padding.Parent = bubble

    return setmetatable({ Model = model, Parts = parts, Base = CFrame.identity, Speech = tag, Bubble = bubble }, DriverRig)
end

function DriverRig:place(base)
    self.Base = base
    self.Parts.Root.CFrame = base * CFrame.new(0, 3, 0)
end

function DriverRig:loadTracks()
    if self.Tracks or not self.Model:IsDescendantOf(workspace) then
        return
    end
    self.Tracks = {}
    for name, id in { Walk = ANIM_WALK, Idle = ANIM_IDLE } do
        local animation = Instance.new("Animation")
        animation.AnimationId = id
        local ok, track = pcall(function()
            return self.Parts.Animator:LoadAnimation(animation)
        end)
        if ok and track then
            track.Looped = true
            self.Tracks[name] = track
        end
    end
    if self.Tracks.Idle then
        self.Tracks.Idle:Play(0.2)
    end
end

function DriverRig:setWalking(walking, speed)
    local walk = self.Tracks and self.Tracks.Walk
    if not walk then
        return
    end
    if walking then
        if not walk.IsPlaying then
            walk:Play(0.15)
        end
        walk:AdjustSpeed(math.max(speed or 8, 4) / 10)
    elseif walk.IsPlaying then
        walk:Stop(0.2)
    end
end

-- Both arms up: "hey, wait!"
function DriverRig:wave()
    tween(self.Parts.RightShoulder, 0.25, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(165)) }, Enum.EasingStyle.Back)
    tween(self.Parts.LeftShoulder, 0.25, { C0 = LEFT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(-165)) }, Enum.EasingStyle.Back)
end

-- Arms down, a little forward: pleading / sulking.
function DriverRig:sulk()
    tween(self.Parts.RightShoulder, 0.3, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(35)) })
    tween(self.Parts.LeftShoulder, 0.3, { C0 = LEFT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(-35)) })
end

function DriverRig:rest()
    tween(self.Parts.RightShoulder, 0.3, { C0 = RIGHT_SHOULDER_C0 })
    tween(self.Parts.LeftShoulder, 0.3, { C0 = LEFT_SHOULDER_C0 })
end

-- A short line in the speech bubble (a Locale token or a string).
function DriverRig:say(text, seconds)
    self.SaySerial = (self.SaySerial or 0) + 1
    local serial = self.SaySerial
    Locale.bind(self.Bubble, "Text", text)
    self.Speech.Enabled = true
    if seconds then
        task.delay(seconds, function()
            if self.SaySerial == serial and self.Model.Parent then
                self.Speech.Enabled = false
            end
        end)
    end
end

function DriverRig:fadeOut(seconds)
    self.Speech.Enabled = false
    for _, descendant in self.Model:GetDescendants() do
        if descendant:IsA("BasePart") and descendant.Name ~= "HumanoidRootPart" then
            tween(descendant, seconds, { Transparency = 1 })
        elseif descendant:IsA("Decal") then
            tween(descendant, seconds, { Transparency = 1 })
        end
    end
    task.delay(seconds + 0.05, function()
        self.Model:Destroy()
    end)
end

return DriverRig
