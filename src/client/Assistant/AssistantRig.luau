--!nonstrict
--[[
    AssistantRig - Sergeant Max, the HQ assistant who teaches new players (AssistantController).
    Your uncle's old partner: a senior warden with a white moustache, an officer's peaked cap
    with a gold band, epaulettes, a hi-vis vest over the navy uniform and a clipboard.

    A standard R6 rig (same joints as a Roblox R6 character, like StaffController's wardens):
    Roblox's own idle and walk animations play on its Animator, and the gestures below turn
    the shoulder / neck joints' C0 on top of them. The root is anchored and moved by CFrame,
    so nothing can knock Max over.

        local rig = AssistantRig.build()       -- { Model, Parts, ... } (not parented)
        rig:place(baseCFrame)                  -- feet on the ground, facing LookVector
        rig:loadTracks() / rig:setWalking(bool)
        rig:gesture("Wave" | "Point" | "Nod" | "Cheer" | "Rest")
        rig:setTalking(bool)                   -- small head bob while a line types
        rig:portrait()                         -- a still copy for the dialogue portrait
]]

local TweenService = game:GetService("TweenService")

local AssistantRig = {}
AssistantRig.__index = AssistantRig

-- Roblox's default R6 animations (the same ones the default Animate script uses)
local ANIM_WALK = "rbxassetid://180426354"
local ANIM_IDLE = "rbxassetid://180435571"

local NAVY = Color3.fromRGB(28, 38, 64)
local NAVY_DARK = Color3.fromRGB(18, 24, 42)
local VEST = Color3.fromRGB(214, 236, 40)
local STRIPE = Color3.fromRGB(225, 228, 234)
local GOLD = Color3.fromRGB(255, 200, 60)
local SKIN = Color3.fromRGB(226, 172, 132)
local WHITE_HAIR = Color3.fromRGB(236, 236, 230)
local PANTS = Color3.fromRGB(24, 27, 36)
local BOOTS = Color3.fromRGB(16, 16, 18)

local HALF = math.pi / 2
local RIGHT_SHOULDER_C0 = CFrame.new(1, 0.5, 0) * CFrame.Angles(0, HALF, 0)
local LEFT_SHOULDER_C0 = CFrame.new(-1, 0.5, 0) * CFrame.Angles(0, -HALF, 0)
local NECK_C0 = CFrame.new(0, 1, 0) * CFrame.Angles(-HALF, 0, math.pi)
-- The clipboard arm: held in front of the chest.
local LEFT_HOLD = LEFT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(-55))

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
    p.CastShadow = true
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

local function tween(object, seconds, goal, style, direction)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

function AssistantRig.build()
    local model = Instance.new("Model")
    model.Name = "SgtMax"
    local parts = {}
    parts.Root = part(model, "HumanoidRootPart", Vector3.new(2, 2, 1), NAVY)
    parts.Root.Anchored = true
    parts.Root.Transparency = 1
    parts.Root.CastShadow = false
    parts.Torso = part(model, "Torso", Vector3.new(2, 2, 1), NAVY, Enum.Material.Fabric)
    parts.Head = part(model, "Head", Vector3.new(2, 1, 1), SKIN)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Head
    mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
    mesh.Parent = parts.Head
    local face = Instance.new("Decal")
    face.Name = "face"
    face.Texture = "rbxasset://textures/face.png"
    face.Parent = parts.Head
    parts.LArm = part(model, "Left Arm", Vector3.new(1, 2, 1), NAVY, Enum.Material.Fabric)
    parts.RArm = part(model, "Right Arm", Vector3.new(1, 2, 1), NAVY, Enum.Material.Fabric)
    parts.LLeg = part(model, "Left Leg", Vector3.new(1, 2, 1), PANTS, Enum.Material.Fabric)
    parts.RLeg = part(model, "Right Leg", Vector3.new(1, 2, 1), PANTS, Enum.Material.Fabric)

    parts.RootJoint = motor("RootJoint", parts.Root, parts.Torso, CFrame.Angles(-HALF, 0, math.pi), CFrame.Angles(-HALF, 0, math.pi))
    parts.Neck = motor("Neck", parts.Torso, parts.Head, NECK_C0, CFrame.new(0, -0.5, 0) * CFrame.Angles(-HALF, 0, math.pi))
    parts.RightShoulder = motor("Right Shoulder", parts.Torso, parts.RArm, RIGHT_SHOULDER_C0, CFrame.new(-0.5, 0.5, 0) * CFrame.Angles(0, HALF, 0))
    parts.LeftShoulder = motor("Left Shoulder", parts.Torso, parts.LArm, LEFT_HOLD, CFrame.new(0.5, 0.5, 0) * CFrame.Angles(0, -HALF, 0))
    motor("Right Hip", parts.Torso, parts.RLeg, CFrame.new(1, -1, 0) * CFrame.Angles(0, HALF, 0), CFrame.new(0.5, 1, 0) * CFrame.Angles(0, HALF, 0))
    motor("Left Hip", parts.Torso, parts.LLeg, CFrame.new(-1, -1, 0) * CFrame.Angles(0, -HALF, 0), CFrame.new(-0.5, 1, 0) * CFrame.Angles(0, -HALF, 0))

    -- hands in skin colour, boots at the bottom of the legs
    for _, arm in { parts.LArm, parts.RArm } do
        weld(arm, part(model, "Hand", Vector3.new(1.02, 0.4, 1.02), SKIN), CFrame.new(0, -0.81, 0))
    end
    for _, leg in { parts.LLeg, parts.RLeg } do
        weld(leg, part(model, "Boot", Vector3.new(1.04, 0.45, 1.1), BOOTS), CFrame.new(0, -0.79, -0.04))
    end

    -- uniform: hi-vis vest with a reflective stripe, gold badge, epaulettes, belt
    weld(parts.Torso, part(model, "Vest", Vector3.new(2.1, 1.7, 1.12), VEST, Enum.Material.Fabric), CFrame.new(0, 0.12, 0))
    weld(parts.Torso, part(model, "Stripe", Vector3.new(2.14, 0.18, 1.16), STRIPE, Enum.Material.Foil), CFrame.new(0, -0.15, 0))
    weld(parts.Torso, part(model, "Belt", Vector3.new(2.06, 0.22, 1.06), Color3.fromRGB(20, 20, 24)), CFrame.new(0, -0.9, 0))
    weld(parts.Torso, part(model, "Buckle", Vector3.new(0.32, 0.22, 0.05), GOLD, Enum.Material.Metal), CFrame.new(0, -0.9, -0.55))
    weld(parts.Torso, part(model, "Badge", Vector3.new(0.34, 0.38, 0.05), GOLD, Enum.Material.Metal), CFrame.new(-0.52, 0.48, -0.6))
    for _, side in { -1, 1 } do
        weld(parts.Torso, part(model, "Epaulette", Vector3.new(0.62, 0.12, 0.92), GOLD, Enum.Material.Metal), CFrame.new(side * 0.72, 1.03, 0))
    end
    -- two sergeant chevrons on the right sleeve
    for index = 0, 1 do
        local chevron = part(model, "Chevron", Vector3.new(1.03, 0.1, 0.5), GOLD)
        weld(parts.RArm, chevron, CFrame.new(0, 0.35 - index * 0.2, 0))
    end

    -- face: white moustache, bushy eyebrows, white sideburns under the cap
    weld(parts.Head, part(model, "Moustache", Vector3.new(0.78, 0.17, 0.14), WHITE_HAIR, Enum.Material.Fabric), CFrame.new(0, -0.17, -0.6))
    for _, side in { -1, 1 } do
        weld(parts.Head, part(model, "MoustacheTip", Vector3.new(0.22, 0.14, 0.12), WHITE_HAIR, Enum.Material.Fabric), CFrame.new(side * 0.44, -0.24, -0.56) * CFrame.Angles(0, 0, side * math.rad(-30)))
        -- above the face's eyes (rbxasset face.png), under the cap's visor
        weld(parts.Head, part(model, "Brow", Vector3.new(0.3, 0.08, 0.1), WHITE_HAIR, Enum.Material.Fabric), CFrame.new(side * 0.22, 0.4, -0.6) * CFrame.Angles(0, 0, side * math.rad(-8)))
        weld(parts.Head, part(model, "Sideburn", Vector3.new(0.12, 0.42, 0.42), WHITE_HAIR, Enum.Material.Fabric), CFrame.new(side * 0.6, 0.1, 0.05))
    end

    -- officer's peaked cap: crown, gold band, black visor, cap badge
    local cap = part(model, "Cap", Vector3.new(1.42, 0.42, 1.42), NAVY_DARK, Enum.Material.Fabric)
    weld(parts.Head, cap, CFrame.new(0, 0.72, 0.04))
    weld(parts.Head, part(model, "CapTop", Vector3.new(1.62, 0.14, 1.66), NAVY, Enum.Material.Fabric), CFrame.new(0, 0.96, 0.02) * CFrame.Angles(math.rad(-4), 0, 0))
    weld(parts.Head, part(model, "CapBand", Vector3.new(1.45, 0.14, 1.45), GOLD, Enum.Material.Fabric), CFrame.new(0, 0.58, 0.04))
    weld(parts.Head, part(model, "Visor", Vector3.new(1.16, 0.08, 0.58), Color3.fromRGB(12, 12, 14), Enum.Material.Glass), CFrame.new(0, 0.53, -0.8) * CFrame.Angles(math.rad(-14), 0, 0))
    weld(parts.Head, part(model, "CapBadge", Vector3.new(0.3, 0.26, 0.05), GOLD, Enum.Material.Metal), CFrame.new(0, 0.76, -0.74))

    -- clipboard in the left hand, held in front of the chest
    local board = part(model, "Clipboard", Vector3.new(0.85, 1.1, 0.08), Color3.fromRGB(150, 104, 62), Enum.Material.Wood)
    weld(parts.LArm, board, CFrame.new(0.25, -1.15, -0.45) * CFrame.Angles(math.rad(-70), math.rad(10), 0))
    weld(board, part(model, "Paper", Vector3.new(0.7, 0.85, 0.02), Color3.fromRGB(245, 245, 240)), CFrame.new(0, -0.06, -0.05))
    weld(board, part(model, "Clip", Vector3.new(0.4, 0.14, 0.06), Color3.fromRGB(170, 174, 182), Enum.Material.Metal), CFrame.new(0, 0.5, -0.06))

    local humanoid = Instance.new("Humanoid")
    humanoid.RigType = Enum.HumanoidRigType.R6
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
    humanoid.EvaluateStateMachine = false -- moved by CFrame, no physics states
    humanoid.Parent = model
    parts.Animator = Instance.new("Animator")
    parts.Animator.Parent = humanoid
    model.PrimaryPart = parts.Root

    return setmetatable({ Model = model, Parts = parts, Base = CFrame.identity }, AssistantRig)
end

-- Feet on the ground at base, facing base.LookVector.
function AssistantRig:place(base)
    self.Base = base
    self.Parts.Root.CFrame = base * CFrame.new(0, 3, 0)
end

-- Tracks need the rig in the world (the Animator plays only there). Loaded once.
function AssistantRig:loadTracks()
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

function AssistantRig:setWalking(walking, speed)
    local walk = self.Tracks and self.Tracks.Walk
    if not walk or walking == self.Walking then
        return
    end
    self.Walking = walking
    if walking then
        walk:Play(0.2)
        walk:AdjustSpeed((speed or 8) / 12)
    else
        walk:Stop(0.25)
    end
end

-- Arm and head poses on top of the idle animation.
function AssistantRig:gesture(name)
    local parts = self.Parts
    self.GestureSerial = (self.GestureSerial or 0) + 1
    local serial = self.GestureSerial
    local right = parts.RightShoulder
    local function still()
        return self.GestureSerial == serial and self.Model.Parent ~= nil
    end
    if name == "Wave" then
        tween(right, 0.3, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(math.rad(-20), 0, math.rad(160)) }, Enum.EasingStyle.Back)
        task.spawn(function()
            task.wait(0.3)
            for _ = 1, 3 do
                if not still() then
                    return
                end
                tween(right, 0.22, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(math.rad(10), 0, math.rad(150)) }, Enum.EasingStyle.Sine).Completed:Wait()
                if not still() then
                    return
                end
                tween(right, 0.22, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(math.rad(-30), 0, math.rad(160)) }, Enum.EasingStyle.Sine).Completed:Wait()
            end
            if still() then
                tween(right, 0.4, { C0 = RIGHT_SHOULDER_C0 })
            end
        end)
    elseif name == "Point" then
        -- straight arm forward, a little up: the body is turned towards the target first
        tween(right, 0.35, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(100)) }, Enum.EasingStyle.Back)
    elseif name == "Cheer" then
        tween(right, 0.25, { C0 = RIGHT_SHOULDER_C0 * CFrame.Angles(0, 0, math.rad(170)) }, Enum.EasingStyle.Back)
        task.delay(1.4, function()
            if still() then
                tween(right, 0.4, { C0 = RIGHT_SHOULDER_C0 })
            end
        end)
    elseif name == "Nod" then
        task.spawn(function()
            for _ = 1, 2 do
                tween(parts.Neck, 0.16, { C0 = NECK_C0 * CFrame.Angles(math.rad(14), 0, 0) }).Completed:Wait()
                tween(parts.Neck, 0.16, { C0 = NECK_C0 }).Completed:Wait()
            end
        end)
        tween(right, 0.4, { C0 = RIGHT_SHOULDER_C0 })
    else -- "Rest"
        tween(right, 0.4, { C0 = RIGHT_SHOULDER_C0 })
    end
end

-- A gentle head bob while a line is being typed.
function AssistantRig:setTalking(talking)
    if talking == self.Talking then
        return
    end
    self.Talking = talking
    local neck = self.Parts.Neck
    if not talking then
        tween(neck, 0.2, { C0 = NECK_C0 })
        return
    end
    task.spawn(function()
        local up = false
        while self.Talking and self.Model.Parent do
            up = not up
            local angle = if up then math.rad(-5) else math.rad(4)
            tween(neck, 0.18, { C0 = NECK_C0 * CFrame.Angles(angle, math.rad(math.random(-4, 4)), 0) }, Enum.EasingStyle.Sine)
            task.wait(0.18)
        end
    end)
end

-- A still, anchored copy for the dialogue portrait (ViewportFrame), facing -Z at the origin.
function AssistantRig:portrait()
    local copy = AssistantRig.build()
    copy:place(CFrame.new())
    -- solve the joints by hand once: every part gets its posed CFrame, then all are anchored
    local model = copy.Model
    local parts = copy.Parts
    local function solve(joint)
        if joint:IsA("Motor6D") or joint:IsA("Weld") then
            joint.Part1.CFrame = joint.Part0.CFrame * joint.C0 * joint.C1:Inverse()
        end
    end
    -- root -> torso -> limbs -> attachments, in that order
    solve(parts.RootJoint)
    for _, joint in parts.Torso:GetChildren() do
        solve(joint)
    end
    for _, descendant in model:GetDescendants() do
        if descendant:IsA("Weld") then
            solve(descendant)
        end
    end
    -- welds on welded parts (paper and clip on the clipboard) need their parent solved first
    for _, descendant in model:GetDescendants() do
        if descendant:IsA("Weld") then
            solve(descendant)
        end
    end
    for _, descendant in model:GetDescendants() do
        if descendant:IsA("BasePart") then
            descendant.Anchored = true
        elseif descendant:IsA("JointInstance") or descendant:IsA("Humanoid") then
            descendant:Destroy()
        end
    end
    return model, parts.Head
end

return AssistantRig
