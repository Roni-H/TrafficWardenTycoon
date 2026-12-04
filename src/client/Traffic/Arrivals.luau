--!nonstrict
--[[
    Arrivals - a new parked car is first seen driving into its bay (Config.Life.ArriveSeconds).
    The server marks the car with ArriveUntil (server time) and Ground (where it stands,
    front along LookVector) and keeps its prompt off until then (ViolationService).

    Here the real car model is moved on this client only (PivotTo) along the lane of the
    nearest street and then into the bay, ending exactly at the server's position. Players
    further than ArriveSeeDistance just see it parked. Nothing here changes what the server
    knows: it is only the picture.

    While a car drives in, its solid parts don't collide on this client (a moving anchored
    car would shove the player around). Collision comes back once it is parked and the
    player is not standing inside it, so nobody gets stuck in a car that parked on them.
    While it drives, spinning wheels (Traffic/Wheels) cover the body's baked ones.

        Arrivals.start()   -- watches Workspace.Violations
        Arrivals.step(dt)  -- every frame (LifeController)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Roads = require(Shared:WaitForChild("Roads"))
local Wheels = require(script.Parent:WaitForChild("Wheels"))

local L = Config.Life

-- the spinning wheels of the cars on the move (Wheels), gone again once parked
local wheelFolder = nil
local function wheelsFor(model)
    local body = model.PrimaryPart or model:FindFirstChild("Body")
    if not body then
        return nil
    end
    if not (wheelFolder and wheelFolder.Parent) then
        wheelFolder = Instance.new("Folder")
        wheelFolder.Name = "ArrivalWheels"
        wheelFolder.Parent = Workspace
    end
    local set = Wheels.add(body, wheelFolder)
    if set then
        set.Body = body
    end
    return set
end

local Arrivals = {}

local driving = {} -- [model] = { Points, Lengths, Total, Started, Duration, Offset, Final, Solid }
local parked = {} -- [model] = { parts } waiting for the player to step out before colliding again

-- Turns collision off on the car's solid parts and returns them (to turn it back on).
local function ghost(model)
    local solid = {}
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") and part.CanCollide then
            part.CanCollide = false
            table.insert(solid, part)
        end
    end
    return solid
end

-- Is the local player's character inside the car's box (plus a small margin)?
local function playerInside(model)
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    local cframe, size = model:GetBoundingBox()
    local localPos = cframe:PointToObjectSpace(root.Position)
    local half = size / 2 + Vector3.new(1.5, 3, 1.5)
    return math.abs(localPos.X) < half.X and math.abs(localPos.Y) < half.Y and math.abs(localPos.Z) < half.Z
end

local function restore(solid)
    for _, part in solid do
        if part.Parent then
            part.CanCollide = true
        end
    end
end

local function cubic(p0, p1, p2, p3, t)
    local u = 1 - t
    return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
end

-- The path as points on the ground: along the lane of the closest street, then a curve into
-- the bay. Off-street spots (car parks, plazas) get a short straight run-in instead.
local function pathFor(ground)
    local final = ground.Position
    local front = Vector3.new(ground.LookVector.X, 0, ground.LookVector.Z).Unit
    local points = {}
    local street = Roads.nearest(final)
    if street and street.Lateral > 6 and street.Lateral < 20 then
        -- drive the way the car will face, on the lane on the bay's side
        local dir = if street.Dir:Dot(front) >= 0 then street.Dir else -street.Dir
        local right = Roads.right(dir)
        local side = if right:Dot(final - street.Center) >= 0 then 1 else -1
        local laneOffset = right * (side * Roads.LANE)
        local y = final.Y
        local function lane(distanceBefore)
            local c = street.Center - dir * distanceBefore + laneOffset
            return Vector3.new(c.X, y, c.Z)
        end
        local runIn = 60
        for k = 0, 5 do
            table.insert(points, lane(runIn - k * (runIn - 14) / 5))
        end
        local b0, b1, b2, b3 = lane(14), lane(6), final - front * 6, final
        for k = 1, 10 do
            table.insert(points, cubic(b0, b1, b2, b3, k / 10))
        end
    else
        for k = 0, 8 do
            table.insert(points, final - front * (30 * (1 - k / 8)))
        end
    end
    return points
end

local function begin(model)
    local ground = model:GetAttribute("Ground")
    local untilTime = model:GetAttribute("ArriveUntil")
    if typeof(ground) ~= "CFrame" or type(untilTime) ~= "number" then
        return
    end
    local left = untilTime - Workspace:GetServerTimeNow() - 0.3
    if left < 1.5 then
        return -- (nearly) there already
    end
    local camera = Workspace.CurrentCamera
    if not camera or (camera.CFrame.Position - ground.Position).Magnitude > L.ArriveSeeDistance then
        return
    end
    local count = 0
    for _ in driving do
        count += 1
    end
    if count >= (L.ArriveAtOnce or 4) then
        return -- enough cars on the move already: this one is simply there
    end
    local points = pathFor(ground)
    local lengths, total = { 0 }, 0
    for i = 2, #points do
        total += (points[i] - points[i - 1]).Magnitude
        lengths[i] = total
    end
    if total < 1 then
        return
    end
    local final = model:GetPivot()
    driving[model] = {
        Points = points,
        Lengths = lengths,
        Total = total,
        Started = os.clock(),
        Duration = math.min(left, total / 9), -- never slower than a crawl
        -- the model's pivot relative to its ground frame (bodies can be turned around)
        Offset = ground:Inverse() * final,
        Final = final,
        GroundY = ground.Position.Y,
        Solid = ghost(model),
        Wheels = wheelsFor(model),
    }
    Arrivals.step(0)
end

-- Position and heading at distance d along the path.
local function sample(state, d)
    local points, lengths = state.Points, state.Lengths
    for i = 2, #points do
        if d <= lengths[i] or i == #points then
            local span = lengths[i] - lengths[i - 1]
            local t = if span > 0 then math.clamp((d - lengths[i - 1]) / span, 0, 1) else 1
            local a, b = points[i - 1], points[i]
            return a:Lerp(b, t), (b - a)
        end
    end
    return points[#points], points[#points] - points[#points - 1]
end

function Arrivals.step(_dt)
    -- parked cars get their collision back once the player is out of them
    for model, solid in parked do
        if not model.Parent then
            parked[model] = nil
        elseif not playerInside(model) then
            restore(solid)
            parked[model] = nil
        end
    end
    for model, state in driving do
        if not model.Parent then
            Wheels.remove(state.Wheels)
            driving[model] = nil
            continue
        end
        local t = math.clamp((os.clock() - state.Started) / state.Duration, 0, 1)
        if t >= 1 then
            model:PivotTo(state.Final)
            Wheels.remove(state.Wheels) -- parked: the body's own wheels are right under them
            driving[model] = nil
            parked[model] = state.Solid
            continue
        end
        -- ease out: quick down the street, slow into the bay
        local eased = 1 - (1 - t) * (1 - t)
        local position, heading = sample(state, eased * state.Total)
        heading = Vector3.new(heading.X, 0, heading.Z)
        if heading.Magnitude < 1e-3 then
            continue
        end
        local ground = CFrame.lookAt(Vector3.new(position.X, state.GroundY, position.Z), Vector3.new(position.X, state.GroundY, position.Z) + heading.Unit)
        model:PivotTo(ground * state.Offset)
        if state.Wheels then
            Wheels.place(state.Wheels, state.Wheels.Body.CFrame)
        end
    end
end

-- Plays an already parked car's drive-in again (the intro films it): the same path into its
-- own bay, ending exactly where it stands. Only the picture on this client. Returns the
-- path's start and end points, or nil when the car can't be shown (not by a street, moving).
function Arrivals.replay(model, seconds)
    local ground = model:GetAttribute("Ground")
    if typeof(ground) ~= "CFrame" or driving[model] then
        return nil
    end
    local points = pathFor(ground)
    local lengths, total = { 0 }, 0
    for i = 2, #points do
        total += (points[i] - points[i - 1]).Magnitude
        lengths[i] = total
    end
    if total < 1 then
        return nil
    end
    local final = model:GetPivot()
    driving[model] = {
        Points = points,
        Lengths = lengths,
        Total = total,
        Started = os.clock(),
        Duration = seconds,
        Offset = ground:Inverse() * final,
        Final = final,
        GroundY = ground.Position.Y,
        Solid = ghost(model),
        Wheels = wheelsFor(model),
    }
    Arrivals.step(0)
    return points[1], points[#points]
end

-- The street beside a bay (Shared/Roads) when a drive-in there comes down a lane, else nil.
function Arrivals.streetOf(ground)
    local street = Roads.nearest(ground.Position)
    if street and street.Lateral > 6 and street.Lateral < 20 then
        return street
    end
    return nil
end

function Arrivals.start()
    local folder = Workspace:WaitForChild("Violations", 30)
    if not folder then
        return
    end
    local function watch(model)
        if model:IsA("Model") then
            -- the attributes are set before the car is parented; wait a frame for the body
            task.defer(begin, model)
        end
    end
    folder.ChildAdded:Connect(watch)
end

return Arrivals
