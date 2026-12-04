--!nonstrict
--[[
    TrafficCars - cars driving the streets around the player, drawn only on this client
    (Config.Life: how many, how fast). They follow the street graph (Shared/Roads): their
    own lane (right-hand traffic), a curve through every crossing, a random street at each
    crossing (towards a running city event's hotspot more often). They slow down behind
    another car, take crossings in turns (one street at a time, never through each other)
    and stop for people and patrol cars in front of them.

    Cost: one anchored, non-colliding MeshPart per car plus 16 small wheel parts (Wheels:
    they spin), all moved with one BulkMoveTo a frame;
    cars further than CarRadius from the camera are recycled and new ones start out of
    sight (CarSpawnMin). Phones and low graphics settings get fewer cars.

        TrafficCars.start()
        TrafficCars.step(dt)   -- every frame (LifeController)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Roads = require(Shared:WaitForChild("Roads"))
local Graphics = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Graphics"))
local Wheels = require(script.Parent:WaitForChild("Wheels"))

local L = Config.Life
local SCALE = Config.Violations.CarScale or 0.75
local FLIP = CFrame.Angles(0, math.pi, 0)
local STUCK_SECONDS = 20 -- standing this long (off screen; 3x on screen): the car is taken away

local TrafficCars = {}

local random = Random.new()
local folder = nil
local kit = {}
local cars = {}
local maxCars = L.Cars
local camera = Workspace.CurrentCamera

-- fewer cars in the light graphics mode (Util/Graphics: Performance, or Auto on a phone)
local function lowEnd()
    return Graphics.light()
end

local function laneAt(from, dir, s)
    return Roads.Nodes[from] + dir * s + Roads.right(dir) * Roads.LANE
end

local function quadratic(p0, p1, p2, t)
    local u = 1 - t
    return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t)
end

local function eventCenter()
    local center = Workspace:GetAttribute("CityEventCenter")
    return if typeof(center) == "Vector3" then center else nil
end

-- The street to take at a crossing: not straight back (unless it is a dead end), and
-- towards the event's hotspot more often while one runs near.
local function nextLink(node, cameFrom)
    local options = {}
    for _, link in Roads.Links[node] or {} do
        if link.To ~= cameFrom then
            table.insert(options, link)
        end
    end
    if #options == 0 then
        for _, link in Roads.Links[node] or {} do
            table.insert(options, link)
        end
    end
    if #options == 0 then
        return nil
    end
    local center = eventCenter()
    if center and random:NextNumber() < 0.7 then
        local best, bestDistance = nil, math.huge
        for _, link in options do
            local distance = (Roads.Nodes[link.To] - center).Magnitude
            if distance < bestDistance then
                best, bestDistance = link, distance
            end
        end
        return best
    end
    return options[random:NextInteger(1, #options)]
end

-- Crossings are taken in turns: cars from one street at a time may be in a crossing, the
-- others wait at its edge. Without this, cars from two sides met in the middle, each
-- waited for the other and then drove through each other into a pile.
local crossings = {} -- [node] = { [car] = the street's other end it came from }
local function crossingFree(node, from)
    local inside = crossings[node]
    if inside then
        for _, otherFrom in inside do
            if otherFrom ~= from then
                return false
            end
        end
    end
    return true
end
local function leaveCrossing(car)
    local node = car.InCrossing
    if node then
        local inside = crossings[node]
        if inside then
            inside[car] = nil
            if next(inside) == nil then
                crossings[node] = nil
            end
        end
        car.InCrossing = nil
    end
end

-- A turn through the crossing at node: from the end of this street's lane to the start of
-- the next one's, bending at the point where the two lanes meet.
local function makeTurn(car, link)
    crossings[car.To] = crossings[car.To] or {}
    crossings[car.To][car] = car.From
    car.InCrossing = car.To
    local node = Roads.Nodes[car.To]
    local p0 = laneAt(car.From, car.Dir, car.Length - Roads.CROSSING)
    local p2 = node + link.Dir * Roads.CROSSING + Roads.right(link.Dir) * Roads.LANE
    local dot = car.Dir:Dot(link.Dir)
    local p1
    if dot > 0.9 then
        p1 = (p0 + p2) / 2
    elseif dot < -0.9 then
        p1 = node + car.Dir * 9 -- U-turn at a dead end
    else
        p1 = node + Roads.right(car.Dir) * Roads.LANE + Roads.right(link.Dir) * Roads.LANE
    end
    local length, last = 0, p0
    for k = 1, 8 do
        local point = quadratic(p0, p1, p2, k / 8)
        length += (point - last).Magnitude
        last = point
    end
    car.Turn = { P0 = p0, P1 = p1, P2 = p2, Length = math.max(length, 1), T = 0, Link = link, Straight = dot > 0.9 }
end

local function enterStreet(car, from, link)
    leaveCrossing(car)
    car.From, car.To, car.Dir, car.Length = from, link.To, link.Dir, link.Length
    car.S = Roads.CROSSING
    car.Turn = nil
end

local function spawnCar(near)
    if #kit == 0 or not camera then
        return false
    end
    local origin = near or camera.CFrame.Position
    local minD = if near then 0 else L.CarSpawnMin
    local maxD = if near then 160 else L.CarRadius
    for _ = 1, 14 do
        local street = Roads.Streets[random:NextInteger(1, #Roads.Streets)]
        local forward = random:NextNumber() < 0.5
        local from = if forward then street.A else street.B
        local to = if forward then street.B else street.A
        local link
        for _, candidate in Roads.Links[from] do
            if candidate.To == to then
                link = candidate
            end
        end
        if link and link.Length > 2 * Roads.CROSSING + 10 then
            local s = random:NextNumber(Roads.CROSSING + 4, link.Length - Roads.CROSSING - 4)
            local position = laneAt(from, link.Dir, s)
            local distance = Vector3.new(position.X - origin.X, 0, position.Z - origin.Z).Magnitude
            local fromCamera = (position - camera.CFrame.Position).Magnitude
            -- (never on top of another car)
            local clear = true
            for _, other in cars do
                if other.Position and (other.Position - position).Magnitude < 14 then
                    clear = false
                    break
                end
            end
            if clear and distance >= minD and distance <= maxD and fromCamera >= L.CarSpawnMin * 0.8 then
                local source = kit[random:NextInteger(1, #kit)]
                local body = source:Clone()
                body.Size = source.Size * SCALE * random:NextNumber(0.97, 1.03)
                body.CastShadow = false -- shadows of moving cars are costly and barely seen
                body.Parent = folder
                local car = {
                    Body = body,
                    Flip = if source:GetAttribute("FacesPlusZ") then FLIP else CFrame.identity,
                    HalfY = body.Size.Y / 2,
                    Speed = L.CarSpeed * 0.6,
                    Cruise = L.CarSpeed * random:NextNumber(0.85, 1.1),
                    Stopped = 0,
                    Event = near ~= nil,
                    Wheels = Wheels.add(body, folder), -- spinning wheels over the baked ones
                }
                enterStreet(car, from, link)
                car.S = s
                table.insert(cars, car)
                return true
            end
        end
    end
    return false
end

-- Where the car is and which way it faces now.
local function pose(car)
    if car.Turn then
        local turn = car.Turn
        local t = math.clamp(turn.T / turn.Length, 0, 1)
        local position = quadratic(turn.P0, turn.P1, turn.P2, t)
        local ahead = quadratic(turn.P0, turn.P1, turn.P2, math.min(t + 0.05, 1))
        local heading = ahead - position
        if heading.Magnitude < 1e-3 then
            heading = turn.Link.Dir
        end
        return position, heading.Unit
    end
    return laneAt(car.From, car.Dir, car.S), car.Dir
end

-- People and patrol cars this car must not drive into.
local obstacles = {}
local function gatherObstacles()
    table.clear(obstacles)
    for _, player in Players:GetPlayers() do
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if root then
            table.insert(obstacles, root.Position)
        end
    end
    local patrol = Workspace:FindFirstChild("PatrolCars")
    if patrol then
        for _, model in patrol:GetChildren() do
            if model:IsA("Model") then
                table.insert(obstacles, model:GetPivot().Position)
            end
        end
    end
end

local parts, frames = {}, {}
function TrafficCars.step(dt)
    if not folder or dt <= 0 then
        return
    end
    camera = Workspace.CurrentCamera
    if not camera then
        return
    end
    local cameraPosition = camera.CFrame.Position
    dt = math.min(dt, 0.1)
    gatherObstacles()

    -- recycle far cars; keep the count up (more near an event's hotspot)
    for index = #cars, 1, -1 do
        local car = cars[index]
        local position = pose(car)
        car.Position = position
        local limit = if car.Event then L.CarRadius + 200 else L.CarRadius + 40
        -- a car stuck for long (a rare ring of cars all waiting for each other) is taken
        -- away where nobody sees it go; one on screen gets much longer
        local _, onScreen = camera:WorldToViewportPoint(position)
        local stuck = car.Stopped > STUCK_SECONDS and (not onScreen or car.Stopped > STUCK_SECONDS * 3)
        if stuck or (position - cameraPosition).Magnitude > limit then
            leaveCrossing(car)
            car.Body:Destroy()
            Wheels.remove(car.Wheels)
            table.remove(cars, index)
        end
    end
    local center = eventCenter()
    local wanted = maxCars
    local eventNear = center and (center - cameraPosition).Magnitude < L.CarRadius + 250
    local eventCars = if maxCars < L.Cars then 1 else L.EventCars -- phones: just one
    if eventNear then
        wanted += eventCars
    end
    if #cars < wanted then
        local eventCount = 0
        for _, car in cars do
            if car.Event then
                eventCount += 1
            end
        end
        if eventNear and eventCount < eventCars then
            spawnCar(center)
        else
            spawnCar(nil)
        end
    end

    table.clear(parts)
    table.clear(frames)
    for _, car in cars do
        local position, heading = pose(car)
        -- how fast it may go: slower into a crossing, behind another car, before a person
        local target = car.Cruise
        if car.Turn then
            target = if car.Turn.Straight then car.Cruise * 0.8 else L.TurnSpeed
        else
            local toCrossing = car.Length - Roads.CROSSING - car.S
            if toCrossing < 22 then
                target = math.min(target, L.TurnSpeed + 6)
            end
            -- the crossing is busy with cars from another street: ease to a stop at its edge
            if toCrossing < 14 and not crossingFree(car.To, car.From) then
                target = math.min(target, math.max(toCrossing, 0) * 1.5)
            end
        end
        local blocked = false
        -- cars never drive through each other (a car stuck for long is taken away above)
        for _, other in cars do
            if other ~= car and other.Position then
                local offset = other.Position - position
                local distance = offset.Magnitude
                if distance < 16 and distance > 0.1 and offset.Unit:Dot(heading) > 0.82 then
                    if distance < 8 then
                        blocked = true
                    else
                        target = math.min(target, (other.Speed or 0) * 0.9)
                    end
                end
            end
        end
        if car.Stopped < 6 then -- after 6 s standing, people are driven past (no blocking forever)
            for _, point in obstacles do
                local offset = Vector3.new(point.X - position.X, 0, point.Z - position.Z)
                local distance = offset.Magnitude
                if distance < 11 and distance > 0.1 and offset.Unit:Dot(heading) > 0.6 then
                    blocked = true
                end
            end
        end
        if blocked then
            target = 0
        end
        local rate = if target < car.Speed then 28 else 10 -- brakes bite harder than the engine
        car.Speed += math.clamp(target - car.Speed, -rate * dt, rate * dt)
        car.Stopped = if car.Speed < 0.5 then car.Stopped + dt else 0

        local move = car.Speed * dt
        if car.Turn then
            car.Turn.T += move
            if car.Turn.T >= car.Turn.Length then
                local link = car.Turn.Link
                enterStreet(car, car.To, link)
            end
        else
            car.S += move
            if car.S >= car.Length - Roads.CROSSING then
                -- (the street is picked once: waiting at a busy crossing keeps the choice)
                local link = car.Next or nextLink(car.To, car.From)
                if link and crossingFree(car.To, car.From) then
                    car.Next = nil
                    makeTurn(car, link)
                else
                    car.Next = link
                    car.S = car.Length - Roads.CROSSING
                    car.Speed = 0
                end
            end
        end

        position, heading = pose(car)
        car.Position = position
        local at = Vector3.new(position.X, position.Y + car.HalfY, position.Z)
        local frame = CFrame.lookAt(at, at + heading) * car.Flip
        table.insert(parts, car.Body)
        table.insert(frames, frame)
        Wheels.collect(car.Wheels, frame, parts, frames)
    end
    if #parts > 0 then
        Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
    end
end

function TrafficCars.start()
    local source = ReplicatedStorage:WaitForChild("TrafficKit", 30)
    if not source or #Roads.Streets == 0 then
        return
    end
    for _, body in source:GetChildren() do
        if body:IsA("BasePart") then
            table.insert(kit, body)
        end
    end
    folder = Instance.new("Folder")
    folder.Name = "Traffic"
    folder.Parent = Workspace
    maxCars = if lowEnd() then L.CarsPhone else L.Cars
    Graphics.Changed:Connect(function()
        maxCars = if lowEnd() then L.CarsPhone else L.Cars
    end)
end

return TrafficCars
