--!nonstrict
--[[
    RideAnimator - the riding animations, drawn by every client for every rider near it.

    No animation assets: each frame it sets the R15 joints' Transform (AnimationConstraint, or
    Motor6D on old rigs; local only,
    never replicated; the rider's own client pauses the Animate script, RideController). What
    a rider does is read from how their character moves, so other players' riders animate
    without any network traffic:

      * speeding up    -> pushing (Push 0..1, a cycle of Config.Ride.Anim.PushSeconds)
      * turning        -> Turn (radians/s, + = left) -> Lean into the turn
      * the local rider tells us exactly when W is held (setLocalPushing), for a crisp start

    Skateboard: sideways stance across the board, knees soft, arms out for balance. Pushing:
    the back (left) foot comes off the board, plants beside it and sweeps back while the front
    knee bends and the body drops; the arms swing against the kick. Coasting: a slow sway.
    Scooter: both hands on the bar; turning, the rider and the scooter lean into the turn,
    the upper body and head turn towards it and the arms work the bar (one pushes, one pulls).
    From slow speed the back foot kicks a few times like on a kick scooter.

    The board leans with the rider: its weld to the root (RideWeld, RideService) is turned
    about the ground line under it, locally.

    Skateboard tricks (playTrick, or the character attribute "RideTrick" = "<kind>:<n>" that
    RideService sets for the other players): the board pops up and spins about its own centre
    while the rider tucks the knees and throws the arms up.
      Kickflip  a full roll along the board's length (toe side)
      Heelflip  the same roll the other way
      ShoveIt   a flat 360 spin under the feet
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local R = Config.Ride
local ANIM = R.Anim
local rad = math.rad
local A = CFrame.Angles
local TAU = math.pi * 2

local RideAnimator = {}

local states = setmetatable({}, { __mode = "k" }) -- [character] = motion state
local jointCache = setmetatable({}, { __mode = "k" }) -- [character] = { [name] = Motor6D }
local posed = {} -- [character] = { Joints = { [Motor6D] = true }, Weld = Weld? }
local weldBase = setmetatable({}, { __mode = "k" }) -- [RideWeld] = C0 as RideService made it
local tricks = setmetatable({}, { __mode = "k" }) -- [character] = { Kind, T } while a trick plays
local trickSeen = setmetatable({}, { __mode = "k" }) -- [character] = last RideTrick attribute
local localPushing = false

local function ease(current, target, rate, dt)
    return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function flat(vector)
    local v = Vector3.new(vector.X, 0, vector.Z)
    return if v.Magnitude > 1e-4 then v.Unit else nil
end

local function yawBetween(from, to)
    local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
    return if from:Cross(to).Y >= 0 then angle else -angle
end

local function jointsOf(character)
    local joints = jointCache[character]
    if not joints then
        joints = {}
        -- R15 rigs now use AnimationConstraint (Avatar Joint Upgrade): Transform works like
        -- Motor6D's and C0 is a read-only alias of Attachment0.CFrame. Old rigs: Motor6D.
        for _, object in character:GetDescendants() do
            if object:IsA("AnimationConstraint") or (object:IsA("Motor6D") and not joints[object.Name]) then
                joints[object.Name] = object
            end
        end
        jointCache[character] = joints
    end
    return joints
end

-- Speed, turn rate and acceleration of a rider, smoothed, plus the push cycle.
local function motionOf(character, root, kind, dt, isLocal)
    local look = flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
    local velocity = root.AssemblyLinearVelocity
    local speed = Vector3.new(velocity.X, 0, velocity.Z):Dot(look)
    local state = states[character]
    if not state or state.Kind ~= kind then
        state = { Kind = kind, Look = look, Speed = speed, Turn = 0, Accel = 0, Push = 0, Phase = 0, Lean = 0, Time = 0 }
        states[character] = state
    end
    if dt > 0 then
        state.Turn = ease(state.Turn, math.clamp(yawBetween(state.Look, look) / dt, -4, 4), 8, dt)
        state.Accel = ease(state.Accel, math.clamp((speed - state.Speed) / dt, -80, 80), 6, dt)
    end
    state.Look, state.Speed = look, speed
    state.Time += dt

    local spec = R.Kinds[kind]
    local airborne = math.abs(velocity.Y) > 6
    local pushing
    if isLocal then
        pushing = localPushing
    else
        pushing = state.Accel > ANIM.PushAccel
    end
    -- the scooter only kicks to get going; the motor does the rest
    local pushTop = if kind == "Scooter" then ANIM.ScooterKickBelow else spec.MaxSpeed * 0.97
    pushing = pushing and not airborne and speed > -1 and speed < pushTop

    -- the cycle runs while pushing and always finishes the kick it started
    if pushing or state.Phase > 0 then
        state.Phase += dt / ANIM.PushSeconds
        if state.Phase >= 1 then
            state.Phase = if pushing then state.Phase - 1 else 0
        end
    end
    state.Push = ease(state.Push, if pushing or state.Phase > 0 then 1 else 0, 7, dt)

    local maxLean = if kind == "Scooter" then ANIM.ScooterMaxLean else ANIM.SkateMaxLean
    local target = math.clamp(state.Turn * math.abs(speed) * ANIM.LeanPerTurn, -maxLean, maxLean)
    state.Lean = ease(state.Lean, if airborne then 0 else target, 6, dt)
    return state
end

-- 0..1 -> 0..1, slow at both ends (the flip snaps round mid-air)
local function smooth(u)
    return u * u * (3 - 2 * u)
end

-- Skateboard: { [joint] = Transform } and how far the body drops (studs). tuck 0..1 = trick.
local function skatePose(state, tuck)
    local w, p, t = state.Push, state.Phase, state.Time
    local sway = math.sin(t * 1.6)
    -- the kick: 0..0.55 the foot is down and sweeps back, then it comes up and forward again
    local down = p < 0.55
    local q = if down then p / 0.55 else (p - 0.55) / 0.45
    local legRoll = if down then lerp(-4, -46, q) else lerp(-46, -4, q) -- back foot along the board
    local legPitch = if down then 18 else 18 + 14 * math.sin(q * math.pi) -- beside the board, toe side
    local legKnee = if down then -6 else -62 * math.sin(q * math.pi) -- lifted on the way back
    local swing = math.sin(p * TAU) -- arms against the leg
    local crouch = if down then math.sin(q * math.pi) else 0.25 * (1 - q)
    local turnBend = math.min(math.abs(state.Lean) / ANIM.SkateMaxLean, 1)

    local pose = {
        Neck = A(rad(-4 * w), rad(-62 - 4 * w), 0),
        Waist = A(rad(lerp(-6, -16, w) - 4 * turnBend), rad(lerp(-8, -2, w)), rad(sway * 2 * (1 - w))),
        RightShoulder = A(rad(-8 * w), 0, rad(lerp(38 + sway * 6, 28 + 30 * swing, w))),
        LeftShoulder = A(rad(10 * w), 0, rad(lerp(-38 + sway * 6, -26 + 30 * swing, w))),
        RightElbow = A(rad(lerp(12, 28, w)), 0, 0),
        LeftElbow = A(rad(lerp(12, 30, w)), 0, 0),
        -- front foot stays on the board, the knee takes the push
        RightHip = A(rad(lerp(10, 18 + 10 * crouch, w) + 6 * turnBend), 0, rad(lerp(9, 5, w))),
        RightKnee = A(rad(lerp(-18, -26 - 22 * crouch, w) - 10 * turnBend), 0, 0),
        -- back foot: on the board when coasting, kicking when pushing
        LeftHip = A(rad(lerp(10, legPitch, w) + 6 * turnBend), 0, rad(lerp(-9, legRoll, w))),
        LeftKnee = A(rad(lerp(-18, legKnee, w) - 10 * turnBend), 0, 0),
    }
    local drop = w * (0.12 + 0.28 * crouch) + 0.1 * turnBend
    if tuck > 0 then
        -- trick: knees up to the chest, arms thrown up and out, eyes on the board
        pose.RightHip = pose.RightHip:Lerp(A(rad(42), 0, rad(8)), tuck)
        pose.LeftHip = pose.LeftHip:Lerp(A(rad(42), 0, rad(-8)), tuck)
        pose.RightKnee = pose.RightKnee:Lerp(A(rad(-78), 0, 0), tuck)
        pose.LeftKnee = pose.LeftKnee:Lerp(A(rad(-78), 0, 0), tuck)
        pose.RightShoulder = pose.RightShoulder:Lerp(A(rad(-20), 0, rad(95)), tuck)
        pose.LeftShoulder = pose.LeftShoulder:Lerp(A(rad(20), 0, rad(-95)), tuck)
        pose.Waist = pose.Waist:Lerp(A(rad(-18), rad(-6), 0), tuck)
        pose.Neck = pose.Neck:Lerp(A(rad(-22), rad(-62), 0), tuck)
        drop = drop * (1 - tuck)
    end
    return pose, CFrame.Angles(0, rad(72), 0), drop, 0.6
end

-- Scooter: hands on the bar, lean and turn into the turn, a kick from slow speed.
local function scooterPose(state)
    local w, p, t = state.Push, state.Phase, state.Time
    local steer = math.clamp(state.Turn / 1.6, -1, 1) -- + = turning left
    local bob = math.sin(t * 2.2) * (1 - w)
    -- kick with the back (right) foot: down and back, then up and forward
    local down = p < 0.5
    local q = if down then p / 0.5 else (p - 0.5) / 0.5
    local kickPitch = if down then lerp(-6, -38, q) else lerp(-38, -6, q)
    local kickKnee = if down then -4 else -48 * math.sin(q * math.pi)
    local crouch = if down then math.sin(q * math.pi) else 0

    local pose = {
        Neck = A(rad(4), rad(22 * steer), 0),
        Waist = A(rad(-7 - 6 * w * crouch + bob), rad(16 * steer), 0),
        -- turning left: the right hand pushes the bar forward, the left pulls it back
        RightShoulder = A(rad(68 + 12 * steer), rad(-4 * steer), rad(-6)),
        LeftShoulder = A(rad(68 - 12 * steer), rad(-4 * steer), rad(6)),
        RightElbow = A(rad(18 - 10 * steer), 0, 0),
        LeftElbow = A(rad(18 + 10 * steer), 0, 0),
        LeftHip = A(rad(6 + 10 * w * crouch), 0, 0),
        LeftKnee = A(rad(-4 - 18 * w * crouch), 0, 0),
        RightHip = A(rad(lerp(-8, kickPitch, w)), 0, 0),
        RightKnee = A(rad(lerp(-4, kickKnee, w)), 0, 0),
    }
    local drop = w * 0.18 * crouch
    return pose, CFrame.identity, drop, 1
end

local function release(character, entry)
    for joint in entry.Joints do
        if joint.Parent then
            joint.Transform = CFrame.identity
        end
    end
    local weld = entry.Weld
    if weld and weld.Parent and weldBase[weld] then
        weld.C0 = weldBase[weld]
    end
    posed[character] = nil
    states[character] = nil
    jointCache[character] = nil
    tricks[character] = nil
end

-- Play a skateboard trick on this character now (the local rider's own jumps).
function RideAnimator.playTrick(character, kind: string)
    tricks[character] = { Kind = kind, T = 0 }
end

-- The local rider holds W (RideController.drive): push now, not when the speed shows it.
function RideAnimator.setLocalPushing(pushing: boolean)
    localPushing = pushing
end

-- Every frame before physics (PreSimulation): animate every rider in range.
function RideAnimator.step(dt)
    dt = math.min(dt or 0, 1 / 15)
    local camera = Workspace.CurrentCamera
    local eye = camera and camera.CFrame.Position or Vector3.zero
    local me = Players.LocalPlayer
    local seen = {}
    for _, other in Players:GetPlayers() do
        local character = other.Character
        local kind = character and character:GetAttribute("Riding")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not (kind and R.Kinds[kind] and root and humanoid) or (root.Position - eye).Magnitude > ANIM.Range then
            continue
        end
        seen[character] = true
        local state = motionOf(character, root, kind, dt, other == me)

        -- a trick another player did (ours started in playTrick already)
        local tag = character:GetAttribute("RideTrick")
        if trickSeen[character] == nil then
            trickSeen[character] = tag or false -- first look: an old trick, don't replay it
        elseif tag ~= trickSeen[character] then
            trickSeen[character] = tag or false
            local trickKind = type(tag) == "string" and string.match(tag, "^(%a+):")
            if trickKind and other ~= me and kind == "Skateboard" then
                tricks[character] = { Kind = trickKind, T = 0 }
            end
        end
        local trick = tricks[character]
        local trickU = 0
        if trick then
            trick.T += dt
            trickU = trick.T / R.Tricks.Seconds
            if trickU >= 1 or kind ~= "Skateboard" then
                tricks[character] = nil
                trick = nil
                trickU = 0
            end
        end
        local tuck = if trick then math.sin(trickU * math.pi) else 0

        local pose, bodyYaw, drop, boardLean
        if kind == "Scooter" then
            pose, bodyYaw, drop, boardLean = scooterPose(state)
        else
            pose, bodyYaw, drop, boardLean = skatePose(state, tuck)
        end

        local entry = posed[character]
        if not entry then
            entry = { Joints = {} }
            posed[character] = entry
        end
        local joints = jointsOf(character)
        for name, transform in pose do
            local joint = joints[name]
            if joint and joint.Parent then
                joint.Transform = transform
                entry.Joints[joint] = true
            end
        end

        -- the whole body: lean into the turn about the ground under the board, drop when
        -- the knees bend, and (skateboard) stand across the board
        local ground = Vector3.new(0, -(root.Size.Y / 2 + humanoid.HipHeight), 0) -- in root space
        local rootJoint = joints.Root
        if rootJoint and rootJoint.Parent then
            local pivot = rootJoint.C0:PointToObjectSpace(ground)
            local lean = CFrame.new(pivot) * CFrame.Angles(0, 0, state.Lean) * CFrame.new(-pivot)
            rootJoint.Transform = lean * CFrame.new(0, -drop, 0) * bodyYaw
            entry.Joints[rootJoint] = true
        end

        -- the board leans with the rider (less for a skateboard: its trucks tilt, not the wheels)
        local model = character:FindFirstChild("Ride_" .. kind)
        local deck = model and model.PrimaryPart
        local weld = deck and deck:FindFirstChild("RideWeld")
        if weld and weld:IsA("Weld") then
            if not weldBase[weld] then
                weldBase[weld] = weld.C0
            end
            entry.Weld = weld
            local base = weldBase[weld]
            local spin = CFrame.identity
            if trick then
                -- about the deck's own centre (the weld's C0 is the deck centre), popped up
                local angle = smooth(trickU) * TAU
                local turn = if trick.Kind == "Kickflip" then CFrame.Angles(0, 0, angle)
                    elseif trick.Kind == "Heelflip" then CFrame.Angles(0, 0, -angle)
                    else CFrame.Angles(0, angle, 0)
                spin = CFrame.new(0, math.sin(trickU * math.pi) * R.Tricks.Lift, 0) * turn
            end
            weld.C0 = CFrame.new(ground) * CFrame.Angles(0, 0, state.Lean * boardLean) * CFrame.new(-ground) * base * spin
        end
    end
    -- riders who got off or went out of range: give the joints back to the animator
    for character, entry in posed do
        if not seen[character] then
            release(character, entry)
        end
    end
end

return RideAnimator
