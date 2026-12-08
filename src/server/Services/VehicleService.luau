--!nonstrict
--[[
    VehicleService - getting in and out of drivable cars (Server/CarBuilder, tag DrivableCar).

      Drive prompt (F)   only the owner (car attribute Owner = UserId) -> DriveSeat
      Get in prompt (G)  anyone -> the nearest free passenger seat (front right, rear)
      VehicleExit        the client asks to get out (F while seated); jumping also works.
                         Whoever leaves a seat is put beside its door (seat attribute Exit).

    Physics: a parked car is anchored (no server work, nothing to push around). When the
    driver sits down the car is unanchored and handed to the driver's client
    (SetNetworkOwner), which runs the suspension and driving (VehicleController). When the
    driver leaves, their client keeps braking it for Config.Vehicle.ParkSeconds, then the car
    is anchored where it stopped. Car attribute Driver = UserId while someone drives.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local CarExit = require(Shared.CarExit)
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local MovementGuard = require(script.Parent.MovementGuard)

local K = Locale.token
local V = Config.Vehicle

local VehicleService = {}

local PASSENGER_SEATS = { "Seat_FR", "Seat_RL", "Seat_RR" }

local notify
local registered = {} -- [car] = { Owner = Player, Parking = number }

local function humanoidOf(player)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") then
        return humanoid, character.HumanoidRootPart
    end
    return nil
end

local function setAnchored(car, anchored)
    for _, part in car:GetDescendants() do
        if part:IsA("BasePart") then
            part.Anchored = anchored
        end
    end
end

-- Put a character that just left `seat` beside the car on the ground: the first free spot
-- (Shared/CarExit, the driver's client picks the same one), else beside its door.
local function placeOutside(car, seat, character)
    local chassis = car.PrimaryPart
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local exit = seat:GetAttribute("Exit")
    if not chassis or not root or typeof(exit) ~= "Vector3" then
        return
    end
    local player = Players:GetPlayerFromCharacter(character)
    if player then
        MovementGuard.allow(player) -- a server move, not the player's
    end
    local free, freeLook = CarExit.spot(car, seat, character)
    if free then
        character:PivotTo(CFrame.lookAlong(free, freeLook))
        return
    end
    local spot = chassis.CFrame:PointToWorldSpace(exit)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { car, character }
    local hit = Workspace:Raycast(spot + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
    local ground = if hit then hit.Position else spot
    local look = chassis.CFrame.LookVector * Vector3.new(1, 0, 1)
    if look.Magnitude < 0.1 then
        look = Vector3.new(0, 0, -1)
    end
    character:PivotTo(CFrame.lookAlong(ground + Vector3.new(0, 3, 0), look.Unit))
end

local function onDriverChanged(car, seat, info)
    local humanoid = seat.Occupant
    local who = humanoid and Players:GetPlayerFromCharacter(humanoid.Parent)
    if who then
        if who ~= info.Owner then
            -- only the prompt seats people, but never let anyone else drive
            humanoid.Sit = false
            return
        end
        info.Parking = (info.Parking or 0) + 1 -- cancels a pending park
        setAnchored(car, false)
        local chassis = car.PrimaryPart
        if chassis then
            pcall(chassis.SetNetworkOwner, chassis, who)
        end
        car:SetAttribute("Driver", who.UserId)
        return
    end
    car:SetAttribute("Driver", nil)
    -- let the old driver's client brake the car to a stop, then park it
    info.Parking = (info.Parking or 0) + 1
    local ticket = info.Parking
    task.delay(V.ParkSeconds, function()
        if info.Parking == ticket and car.Parent and not car:GetAttribute("Driver") then
            setAnchored(car, true)
        end
    end)
end

local function watchSeat(car, seat, info)
    local last = nil -- the humanoid in this seat, to know who just left
    seat:GetPropertyChangedSignal("Occupant"):Connect(function()
        local humanoid = seat.Occupant
        if humanoid then
            last = humanoid
        else
            local leaving = last
            last = nil
            if leaving and leaving.Parent and leaving.Health > 0 then
                task.defer(placeOutside, car, seat, leaving.Parent)
            end
        end
        if seat.Name == "DriveSeat" then
            onDriverChanged(car, seat, info)
        end
    end)
end

local function near(car, root)
    local chassis = car.PrimaryPart
    return chassis and (chassis.Position - root.Position).Magnitude <= V.EnterDistance + 6
end

local function enterDriver(car, info, player)
    local humanoid, root = humanoidOf(player)
    local seat = car:FindFirstChild("DriveSeat")
    if not humanoid or not seat or humanoid.SeatPart or not near(car, root) then
        return
    end
    if player ~= info.Owner then
        notify:FireClient(player, K("gear.not_yours", { name = info.Owner.DisplayName }))
        return
    end
    if seat.Occupant then
        notify:FireClient(player, K("car.taken"))
        return
    end
    seat:Sit(humanoid)
end

local function enterPassenger(car, player)
    local humanoid, root = humanoidOf(player)
    if not humanoid or humanoid.SeatPart or not near(car, root) then
        return
    end
    local best, bestDistance = nil, math.huge
    for _, name in PASSENGER_SEATS do
        local seat = car:FindFirstChild(name)
        if seat and not seat.Occupant then
            local distance = (seat.Position - root.Position).Magnitude
            if distance < bestDistance then
                best, bestDistance = seat, distance
            end
        end
    end
    if not best then
        notify:FireClient(player, K("car.full"))
        return
    end
    best:Sit(humanoid)
end

local function addPrompt(attachment, name, action, key, gamepad, order)
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = name
    prompt.ActionText = Locale.get(action)
    prompt.ObjectText = Locale.get("car.object")
    prompt:SetAttribute("ActionKey", action) -- the client shows it in its own language
    prompt.KeyboardKeyCode = key
    prompt.GamepadKeyCode = gamepad
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = V.EnterDistance
    prompt.RequiresLineOfSight = false
    prompt.UIOffset = Vector2.new(0, order * 70)
    prompt.Parent = attachment
    return prompt
end

-- Call after the car is built, placed and parented. owner = the Player who may drive it.
function VehicleService.register(car, owner)
    local chassis = car.PrimaryPart
    if not chassis or registered[car] then
        return
    end
    local info = { Owner = owner, Parking = 0 }
    registered[car] = info
    car:SetAttribute("Owner", owner.UserId)
    setAnchored(car, true)

    local attachment = Instance.new("Attachment")
    attachment.Name = "PromptPoint"
    attachment.Position = Vector3.new(0, 1, 0)
    attachment.Parent = chassis
    local drive = addPrompt(attachment, "DrivePrompt", "car.drive", Enum.KeyCode.F, Enum.KeyCode.ButtonY, 0)
    local ride = addPrompt(attachment, "RidePrompt", "car.ride", Enum.KeyCode.G, Enum.KeyCode.ButtonX, 1)
    drive.Triggered:Connect(function(player)
        enterDriver(car, info, player)
    end)
    ride.Triggered:Connect(function(player)
        enterPassenger(car, player)
    end)

    for _, seat in car:GetChildren() do
        if seat:IsA("Seat") or seat:IsA("VehicleSeat") then
            watchSeat(car, seat, info)
        end
    end
    car.Destroying:Once(function()
        registered[car] = nil
    end)
end

-- The seat a player sits in, if it belongs to a registered car.
local function carSeatOf(player)
    local humanoid = humanoidOf(player)
    local seat = humanoid and humanoid.SeatPart
    local car = seat and seat.Parent
    if car and registered[car] then
        return seat, humanoid
    end
    return nil
end

function VehicleService.start()
    notify = Remotes.get("Notify")
    Remotes.get("VehicleExit").OnServerEvent:Connect(function(player)
        local seat, humanoid = carSeatOf(player)
        if not seat then
            return
        end
        local weld = seat:FindFirstChild("SeatWeld")
        if weld then
            weld:Destroy() -- Occupant clears and watchSeat puts them by the door
        end
        humanoid.Sit = false
    end)
end

return VehicleService
