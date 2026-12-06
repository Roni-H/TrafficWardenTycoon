--!nonstrict
--[[
    Departures - parked cars leaving, played on this client only. The server marks the car
    (and the tow truck) with attributes in server time, leaves it standing where it is and
    destroys it once the time is up. Here the model is moved locally, so nothing is sent to
    the players every frame (the parked cars are streamed to everyone, near or far).

      Drive-off (DriverService.driveOff): LeaveAt (server time) and LeaveDir (Vector3). From
        LeaveAt the car pulls away Config.Drivers.DriveOff.Distance studs, faster and faster.
      Tow (ViolationService towAway): TowAt and TowLook on the truck and the car; TowStop (where
        the truck stops) on the truck, TowBed (the car's frame on the bed) on the car. The
        timings are Config.Extras.Tow.

    Everything follows the server clock, so a late look (or a truck streaming in late) shows
    the same moment as everyone else. A leaving car doesn't collide on this client: an
    anchored car sliding through the player would shove them around.

        Departures.start()   -- watches Workspace.Violations
        Departures.step(dt)  -- every frame (LifeController)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local DRIVE = Config.Drivers.DriveOff
local TOW = Config.Extras.Tow

local Departures = {}

local moving = {} -- [model] = { Kind = "Drive" | "Truck" | "Car", At, ..., Last }

local function ghost(model)
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") then
            part.CanCollide = false
        end
    end
end

local function smooth(alpha)
    return alpha * alpha * (3 - 2 * alpha)
end

local function track(model)
    if moving[model] or not model:IsA("Model") then
        return
    end
    local leaveAt, dir = model:GetAttribute("LeaveAt"), model:GetAttribute("LeaveDir")
    if type(leaveAt) == "number" and typeof(dir) == "Vector3" then
        moving[model] = { Kind = "Drive", At = leaveAt, Dir = dir, From = model:GetPivot() }
        ghost(model)
        return
    end
    local towAt, look = model:GetAttribute("TowAt"), model:GetAttribute("TowLook")
    if type(towAt) ~= "number" or typeof(look) ~= "Vector3" then
        return
    end
    local stop, bed = model:GetAttribute("TowStop"), model:GetAttribute("TowBed")
    if typeof(stop) == "CFrame" then
        moving[model] = { Kind = "Truck", At = towAt, Look = look, Stop = stop }
    elseif typeof(bed) == "CFrame" then
        moving[model] = { Kind = "Car", At = towAt, Look = look, Bed = bed, From = model:GetPivot() }
        ghost(model)
    end
end

-- Where the model is `t` seconds after its start.
local function frameAt(state, t)
    if state.Kind == "Drive" then
        local alpha = math.clamp(t / DRIVE.Seconds, 0, 1)
        return state.From + state.Dir * (DRIVE.Distance * alpha * alpha)
    end
    local liftStart = TOW.InSeconds + TOW.PauseSeconds
    local awayStart = liftStart + TOW.LiftSeconds + TOW.RestSeconds
    local away = smooth(math.clamp((t - awayStart) / TOW.AwaySeconds, 0, 1))
    local offset = state.Look * (TOW.AwayDistance * away)
    if state.Kind == "Truck" then
        local into = smooth(math.clamp(t / TOW.InSeconds, 0, 1))
        return (state.Stop * CFrame.new(0, 0, -TOW.InDistance)):Lerp(state.Stop, into) + offset
    end
    local lift = smooth(math.clamp((t - liftStart) / TOW.LiftSeconds, 0, 1))
    return state.From:Lerp(state.Bed, lift) + Vector3.new(0, math.sin(lift * math.pi) * TOW.LiftHeight, 0) + offset
end

function Departures.step(_dt)
    if not next(moving) then
        return
    end
    local now = Workspace:GetServerTimeNow()
    for model, state in moving do
        if not model.Parent then
            moving[model] = nil
            continue
        end
        local frame = frameAt(state, now - state.At)
        if frame ~= state.Last then -- standing still (waiting, on the bed, gone): no move
            state.Last = frame
            model:PivotTo(frame)
        end
    end
end

function Departures.start()
    local folder = Workspace:WaitForChild("Violations", 30)
    if not folder then
        return
    end
    local function watch(model)
        if not model:IsA("Model") then
            return
        end
        -- a tow truck arrives with its attributes; a parked car gets them later
        task.defer(track, model)
        model:GetAttributeChangedSignal("LeaveAt"):Connect(function()
            track(model)
        end)
        model:GetAttributeChangedSignal("TowAt"):Connect(function()
            track(model)
        end)
    end
    folder.ChildAdded:Connect(watch)
    for _, model in folder:GetChildren() do
        watch(model)
    end
end

return Departures
