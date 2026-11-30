--!nonstrict
--[[
    VehicleController - drives the car you sit in and animates every car near you.

    Driving (only the driver's client, which owns the car's physics - VehicleService):
    a raycast car. Each wheel casts a ray down from its mount: the hit squeezes a spring
    (stiffness from the car's mass and Config.Vehicle.Sag, damped), the tyre stops sideways
    sliding up to a friction limit, and throttle / brake / handbrake push the car along the
    ground. Throttle and steering come from the DriveSeat (keyboard, gamepad and the touch
    stick all fill ThrottleFloat / SteerFloat). Space / ButtonX = handbrake, F / ButtonY =
    get out (also as touch buttons). After the driver gets out their client keeps braking
    the car until the server parks (anchors) it.

    Looks (every client, cars within Config.Vehicle.VisualRange): wheels follow the ground,
    spin with the speed and steer (from the seat's replicated SteerFloat), the steering wheel
    turns, brake lights glow, the engine sound follows the speed. All local: the Joint welds'
    C0 and the sounds are never replicated.

    Prompts (VehicleService puts them on every car): the owner sees "Drive", everyone else
    "Get in"; both hide while you sit anywhere.

    UiBus state for the rest of the HUD: "Driving" = true while I drive a car (the minimap
    grows), "InVehicle" = true while I sit in any car, also as a passenger or in a map car
    with a VehicleSeat (InspectController hides the car prompts then).
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CarExit = require(Shared:WaitForChild("CarExit"))
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local FrameBudget = require(Client:WaitForChild("Util"):WaitForChild("FrameBudget"))
local UiBus = require(Client:WaitForChild("Util"):WaitForChild("UiBus"))

local L = Locale.get
local V = Config.Vehicle

local VehicleController = {}

local ENGINE_SOUND = "rbxassetid://80317022777602"
local KMH = 1.008 -- studs/s -> km/h (1 stud = 0.28 m)
local BRAKE_ON = Color3.fromRGB(255, 45, 45)
local BRAKE_OFF = Color3.fromRGB(150, 20, 24)
local INERTIA = 20 -- yaw inertia ~ mass * this for a 14 x 6 stud car
local TWO_PI = math.pi * 2

local player = Players.LocalPlayer
local cars = {} -- [car Model] = view
local driving = nil -- view of the car I drive
local parking = nil -- view of the car I just left (still braking it)
local seatedIn = nil -- the seat part I sit in (any car)
local handbrake = false
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function refreshFilter()
    local list = {}
    for car in cars do
        table.insert(list, car)
    end
    for _, other in Players:GetPlayers() do
        if other.Character then
            table.insert(list, other.Character)
        end
    end
    rayParams.FilterDescendantsInstances = list
end

local function reach(view)
    return V.SuspensionLength + V.Sag + view.Radius
end

-- Steering angle (radians, + = left) the wheels move towards.
local function steerTowards(view, steerInput, speed, dt)
    local maxSpeed = view.Car:GetAttribute("MaxSpeed") or 70
    local fraction = math.clamp(math.abs(speed) / maxSpeed, 0, 1)
    local maxSteer = math.rad(V.SteerAngle + (V.SteerAngleAtTop - V.SteerAngle) * fraction)
    local target = -steerInput * maxSteer
    local rate = if math.abs(target) > math.abs(view.Steer) then V.SteerSpeed else V.SteerReturn
    view.Steer += (target - view.Steer) * (1 - math.exp(-rate * dt))
end

-- Physics ------------------------------------------------------------------------------------

local function simulate(view, dt, controlled)
    local chassis = view.Chassis
    if chassis.Anchored or not chassis:IsDescendantOf(Workspace) then
        return
    end
    dt = math.min(dt, 1 / 20)
    local cf = chassis.CFrame
    local up = cf.UpVector
    local forward = cf.LookVector
    local mass = chassis.AssemblyMass
    local perWheel = mass / 4
    local stiffness = perWheel * Workspace.Gravity / V.Sag
    local damping = 2 * V.Damping * math.sqrt(stiffness * perWheel)
    local length = reach(view)
    local com = chassis.AssemblyCenterOfMass
    local velocity = chassis.AssemblyLinearVelocity
    local maxSpeed = view.Car:GetAttribute("MaxSpeed") or 70
    local accel = view.Car:GetAttribute("Accel") or 40

    local throttle, steerInput, hand = 0, 0, true
    if controlled and view.Seat then
        throttle = view.Seat.ThrottleFloat
        steerInput = view.Seat.SteerFloat
        hand = handbrake
    end
    steerTowards(view, steerInput, velocity:Dot(forward), dt)

    local grounded, normals = 0, Vector3.zero
    for _, wheel in view.Wheels do
        local mount = cf:PointToWorldSpace(wheel.Mount)
        local hit = Workspace:Raycast(mount, -up * length, rayParams)
        if hit then
            local squeeze = length - hit.Distance
            local pointVelocity = chassis:GetVelocityAtPosition(hit.Position)
            local closing = -pointVelocity:Dot(up)
            local load = math.max(stiffness * squeeze + damping * closing, 0)
            local normal = hit.Normal
            local heading = if wheel.Front then CFrame.fromAxisAngle(up, view.Steer):VectorToWorldSpace(forward) else forward
            local along = heading - normal * heading:Dot(normal)
            if along.Magnitude > 0.01 then
                along = along.Unit
                local right = along:Cross(normal)
                local grip = V.GripRate
                if hand and not wheel.Front then
                    grip *= V.HandbrakeGrip
                end
                local side = -pointVelocity:Dot(right) * perWheel * (1 - math.exp(-grip * dt))
                local limit = V.FrictionLimit * load * dt
                side = math.clamp(side, -limit, limit)
                -- sideways grip acts at the centre of mass height: cornering can't roll it over
                local at = mount - up * (mount - com):Dot(up)
                chassis:ApplyImpulseAtPosition(right * side, at)
            end
            chassis:ApplyImpulseAtPosition(up * load * dt, hit.Position)
            grounded += 1
            normals += normal
            wheel.Distance = hit.Distance
        else
            wheel.Distance = length
        end
    end

    local spin = chassis.AssemblyAngularVelocity
    if grounded > 0 then
        local normal = normals.Unit
        local ahead = forward - normal * forward:Dot(normal)
        ahead = if ahead.Magnitude > 0.01 then ahead.Unit else forward
        local speed = velocity:Dot(ahead)
        local push, brake = 0, 0 -- studs/s^2: push = engine, brake = always against the motion
        if throttle > 0.05 then
            if speed < -1 then
                brake = V.BrakeDecel * throttle
            else
                push = accel * throttle * math.max(1 - (speed / maxSpeed) ^ 2, 0)
            end
        elseif throttle < -0.05 then
            if speed > 1 then
                brake = V.BrakeDecel * -throttle
            else
                push = accel * 0.7 * throttle * math.max(1 - (speed / V.ReverseSpeed) ^ 2, 0)
            end
        else
            brake = V.CoastDecel
        end
        if hand then
            brake += V.HandbrakeDecel
        end
        -- a brake stops the car but never pushes it backwards
        local stop = -math.sign(speed) * math.min(brake, math.abs(speed) / dt)
        chassis:ApplyImpulse(ahead * (push + stop) * mass * dt * (grounded / 4))
        -- calm a spin that nobody asked for
        if math.abs(steerInput) < 0.1 and not hand then
            local yaw = spin:Dot(up)
            chassis:ApplyAngularImpulse(-up * yaw * mass * INERTIA * (1 - math.exp(-V.YawDamping * dt)))
        end
        if grounded == 4 and up.Y > 0.8 then
            view.LastGood = cf
        end
    else
        chassis:ApplyAngularImpulse(-spin * mass * INERTIA * (1 - math.exp(-V.AirDamping * dt)))
    end

    -- upside down and stuck, or fell off the map: back on its wheels
    local stuck = up.Y < 0.3 and velocity.Magnitude < 6
    view.FlipTime = if stuck then (view.FlipTime or 0) + dt else 0
    local fell = view.LastGood and cf.Position.Y < view.LastGood.Position.Y - 80
    if view.FlipTime > V.FlipSeconds or fell then
        view.FlipTime = 0
        local base = if fell then view.LastGood else cf
        local look = base.LookVector * Vector3.new(1, 0, 1)
        if look.Magnitude < 0.1 then
            look = Vector3.new(0, 0, -1)
        end
        view.Car:PivotTo(CFrame.lookAlong(base.Position + Vector3.new(0, 4, 0), look.Unit))
        chassis.AssemblyLinearVelocity = Vector3.zero
        chassis.AssemblyAngularVelocity = Vector3.zero
    end
end

-- Looks --------------------------------------------------------------------------------------

local function animate(view, dt, mine)
    local chassis = view.Chassis
    local cf = chassis.CFrame
    local speed = chassis.AssemblyLinearVelocity:Dot(cf.LookVector)
    local seat = view.Seat
    local length = reach(view)
    if not mine then
        steerTowards(view, seat and seat.SteerFloat or 0, speed, dt)
        if not chassis.Anchored or not view.Settled then
            view.Settled = chassis.Anchored
            local up = cf.UpVector
            for _, wheel in view.Wheels do
                local hit = Workspace:Raycast(cf:PointToWorldSpace(wheel.Mount), -up * length, rayParams)
                wheel.Distance = if hit then hit.Distance else length
            end
        end
    end
    for _, wheel in view.Wheels do
        local drop = math.clamp((wheel.Distance or length) - view.Radius, 0, V.SuspensionLength + V.Sag)
        wheel.Spin = (wheel.Spin - speed / view.Radius * dt) % TWO_PI
        local turn = if wheel.Front then view.Steer else 0
        wheel.Joint.C0 = CFrame.new(wheel.Mount - Vector3.new(0, drop, 0)) * CFrame.Angles(0, turn, 0) * CFrame.Angles(wheel.Spin, 0, 0)
    end
    if view.SteeringJoint then
        local turn = view.Steer / math.rad(V.SteerAngle) * math.rad(V.SteeringWheelTurn)
        view.SteeringJoint.C0 = view.SteeringRest * CFrame.Angles(turn, 0, 0)
    end
    local throttle = seat and seat.ThrottleFloat or 0
    local braking = (throttle * speed < -1) or (mine and handbrake)
    if braking ~= view.Braking then
        view.Braking = braking
        for _, light in view.BrakeLights do
            light.Color = if braking then BRAKE_ON else BRAKE_OFF
        end
    end
    if view.Engine then
        local running = seat ~= nil and seat.Occupant ~= nil
        local fraction = math.clamp(math.abs(speed) / (view.Car:GetAttribute("MaxSpeed") or 70), 0, 1)
        view.Engine.Volume = if running then 0.25 + fraction * 0.4 else 0
        view.Engine.PlaybackSpeed = 0.7 + fraction * 1.0 + math.abs(throttle) * 0.08
    end
end

-- Cars coming and going ------------------------------------------------------------------------

local function refreshPrompts(view)
    local mine = view.Car:GetAttribute("Owner") == player.UserId
    local seated = seatedIn ~= nil
    for _, prompt in view.Car:GetDescendants() do
        if prompt:IsA("ProximityPrompt") then
            local key = prompt:GetAttribute("ActionKey")
            if key then
                prompt.ActionText = L(key)
                prompt.ObjectText = L("car.object")
            end
            if prompt.Name == "DrivePrompt" then
                prompt.Enabled = mine and not seated
            elseif prompt.Name == "RidePrompt" then
                prompt.Enabled = not mine and not seated
            end
        end
    end
end

local function addCar(car)
    if cars[car] or not car:IsA("Model") then
        return
    end
    local chassis = car.PrimaryPart or car:WaitForChild("Chassis", 10)
    if not chassis or not car.Parent then
        return
    end
    local view = {
        Car = car,
        Chassis = chassis,
        Seat = car:FindFirstChild("DriveSeat"),
        Radius = car:GetAttribute("WheelRadius") or 1.2,
        Steer = 0,
        Wheels = {},
        BrakeLights = {},
    }
    for _, part in car:GetChildren() do
        local joint = part:FindFirstChild("Joint")
        if part:GetAttribute("MountX") and joint then
            table.insert(view.Wheels, {
                Part = part,
                Joint = joint,
                Mount = Vector3.new(part:GetAttribute("MountX"), part:GetAttribute("MountY"), part:GetAttribute("MountZ")),
                Front = part:GetAttribute("Front") == true,
                Spin = 0,
            })
        elseif part.Name == "SteeringWheel" and joint then
            view.SteeringJoint = joint
            view.SteeringRest = part:GetAttribute("RestC0") or joint.C0
        elseif part.Name == "BrakeLight" then
            table.insert(view.BrakeLights, part)
        end
    end
    local engine = Instance.new("Sound")
    engine.Name = "EngineLocal"
    engine.SoundId = ENGINE_SOUND
    engine.Looped = true
    engine.Volume = 0
    engine.RollOffMinDistance = 12
    engine.RollOffMaxDistance = 140
    engine.Parent = chassis
    engine:Play()
    view.Engine = engine
    cars[car] = view
    refreshFilter()
    refreshPrompts(view)
    car:GetAttributeChangedSignal("Owner"):Connect(function()
        refreshPrompts(view)
    end)
end

local function removeCar(car)
    local view = cars[car]
    if not view then
        return
    end
    cars[car] = nil
    if view.Engine then
        view.Engine:Destroy()
    end
    if driving == view then
        driving = nil
    end
    if parking == view then
        parking = nil
    end
    refreshFilter()
end

-- Getting in and out -------------------------------------------------------------------------

local hud, speedLabel, hintLabel

local function buildHud()
    local T = Ui.Theme
    hud = Ui.new("ScreenGui", { Name = "CarHud", ResetOnSpawn = false, Enabled = false, DisplayOrder = 3, Parent = player:WaitForChild("PlayerGui") })
    local panel = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -24),
        Size = UDim2.fromOffset(220, 74),
        BackgroundColor3 = T.Surface,
        BackgroundTransparency = 0.15,
        Parent = hud,
    })
    Ui.corner(panel, 18)
    Ui.stroke(panel, T.CardStroke)
    speedLabel = Ui.text(panel, "0", 34, { Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 40), Font = Enum.Font.FredokaOne, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    hintLabel = Ui.fit(Ui.text(panel, "", 14, { Position = UDim2.new(0, 10, 1, -26), Size = UDim2.new(1, -20, 0, 18), TextColor3 = T.SubText, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false }))
end

local function onHandbrake(_, state)
    if state == Enum.UserInputState.Begin then
        handbrake = true
    elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
        handbrake = false
    end
    return Enum.ContextActionResult.Sink
end

local function onExit(_, state)
    if state == Enum.UserInputState.Begin then
        Remotes.get("VehicleExit"):FireServer()
    end
    return Enum.ContextActionResult.Sink
end

local function setControls(driver, passenger)
    ContextActionService:UnbindAction("CarHandbrake")
    ContextActionService:UnbindAction("CarExit")
    handbrake = false
    local high = Enum.ContextActionPriority.High.Value
    if driver then
        ContextActionService:BindActionAtPriority("CarHandbrake", onHandbrake, true, high, Enum.KeyCode.Space, Enum.KeyCode.ButtonX)
        ContextActionService:SetTitle("CarHandbrake", L("car.handbrake"))
        ContextActionService:SetPosition("CarHandbrake", UDim2.new(1, -170, 1, -170))
    end
    if driver or passenger then
        ContextActionService:BindActionAtPriority("CarExit", onExit, true, high, Enum.KeyCode.F, Enum.KeyCode.ButtonY)
        ContextActionService:SetTitle("CarExit", L("car.exit"))
        ContextActionService:SetPosition("CarExit", UDim2.new(1, -95, 1, -250))
    end
end

-- Getting out. The client owns its character's physics, so the server's move beside the car
-- (VehicleService.placeOutside) can be undone here: the character is still where the seat
-- was, inside the car's body, trips over and lies there for seconds. So the client puts it
-- down too, on the same free spot (Shared/CarExit), standing, and it may not fall over for a
-- moment while the car settles.
local NO_TRIP = 1.5 -- seconds without falling over after getting out
local function stepOut(seat)
    local car = seat.Parent
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not car or not humanoid or not root or humanoid.Health <= 0 or humanoid.SeatPart then
        return
    end
    if CarExit.isBeside(car, root.Position) then
        return -- already out beside the car (the server's move held): leave it be
    end
    local spot, look = CarExit.spot(car, seat, character)
    if not spot then
        return -- nowhere free: leave it to the server
    end
    humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
    humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    character:PivotTo(CFrame.lookAlong(spot, look))
    humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
    task.delay(NO_TRIP, function()
        if humanoid.Parent then
            humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
        end
    end)
end

local function onSeated(active, seatPart)
    local car = active and seatPart and seatPart.Parent
    local view = car and cars[car]
    local wasDriving = driving
    if not active and seatedIn then
        -- once the seat weld is gone (this event), then again after the server's move
        local seat = seatedIn
        task.defer(stepOut, seat)
        task.delay(0.25, stepOut, seat)
    end
    seatedIn = if view then seatPart else nil
    if view and seatPart.Name == "DriveSeat" then
        driving = view
        if parking == view then
            parking = nil
        end
        setControls(true, false)
    else
        driving = nil
        setControls(false, if view then true else false)
    end
    if wasDriving and wasDriving ~= driving then
        parking = wasDriving
        parking.Until = os.clock() + V.ParkSeconds + 0.5
    end
    hud.Enabled = driving ~= nil
    UiBus.set("Driving", driving ~= nil)
    -- `view` is false (not nil) when standing up: test it as a boolean
    local inMapCar = active == true and seatPart ~= nil and seatPart:IsA("VehicleSeat")
    UiBus.set("InVehicle", if view or inMapCar then true else false)
    hintLabel.Text = L("car.hint")
    for _, other in cars do
        refreshPrompts(other)
    end
end

local function watchCharacter(character)
    local humanoid = character:WaitForChild("Humanoid", 10)
    if not humanoid then
        return
    end
    humanoid.Seated:Connect(onSeated)
    onSeated(false, nil)
end

function VehicleController.start()
    buildHud()
    CollectionService:GetInstanceAddedSignal("DrivableCar"):Connect(function(car)
        task.spawn(addCar, car)
    end)
    CollectionService:GetInstanceRemovedSignal("DrivableCar"):Connect(removeCar)
    for _, car in CollectionService:GetTagged("DrivableCar") do
        task.spawn(addCar, car)
    end
    player.CharacterAdded:Connect(watchCharacter)
    if player.Character then
        task.spawn(watchCharacter, player.Character)
    end
    Locale.Changed:Connect(function()
        for _, view in cars do
            refreshPrompts(view)
        end
        if hintLabel then
            hintLabel.Text = L("car.hint")
        end
        if driving then
            setControls(true, false)
        end
    end)
    task.spawn(function()
        while true do
            task.wait(1)
            refreshFilter()
        end
    end)

    RunService.PreSimulation:Connect(FrameBudget.wrap("CarDrive", function(dt)
        if driving then
            simulate(driving, dt, true)
        end
        if parking then
            if os.clock() > parking.Until then
                parking = nil
            else
                simulate(parking, dt, false)
            end
        end
    end))

    RunService.PreRender:Connect(FrameBudget.wrap("CarVisuals", function(dt)
        local camera = Workspace.CurrentCamera
        local eye = camera and camera.CFrame.Position or Vector3.zero
        for car, view in cars do
            if not view.Chassis.Parent then
                continue
            end
            local mine = view == driving or view == parking
            if mine or (view.Chassis.Position - eye).Magnitude < V.VisualRange then
                animate(view, dt, mine)
            elseif view.Engine and view.Engine.Volume > 0 then
                view.Engine.Volume = 0
            end
            _ = car
        end
        if driving then
            local speed = driving.Chassis.AssemblyLinearVelocity:Dot(driving.Chassis.CFrame.LookVector)
            speedLabel.Text = L("car.kmh", { n = math.floor(math.abs(speed) * KMH + 0.5) })
        end
    end))
end

return VehicleController
