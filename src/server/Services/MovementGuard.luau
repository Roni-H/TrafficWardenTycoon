--!nonstrict
--[[
    MovementGuard - the server's check on where players say they are. A character is moved by
    its own client (and a patrol car by its driver's), so a cheat could teleport from car to
    car or race across town, and every "are you close enough" check would believe it.

    Every Config.AntiCheat.CheckSeconds each character's horizontal move is compared with the
    fastest that player can go: sitting = the fastest patrol car, on foot = their walk speed
    (all boosts) or the fastest ride, x SpeedSlack plus FreeStuds. Falling is not checked.
    A frozen (lagging) client that catches up gets the time it stood still, up to MaxGapSeconds.

    Too far: the character is put back where it last was (out of a car first) and for
    SuspectSeconds the player is not trusted: MovementGuard.near() says no, so tickets,
    photos, extras, secrets and building refuse with "too far".

    The server's own teleports call MovementGuard.allow(player) first, so they never count.

        MovementGuard.trusted(player)          -> boolean
        MovementGuard.near(player, position, distance) -> boolean (trusted and within distance)
        MovementGuard.allow(player, seconds?)  -- a server teleport is coming
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Gear = require(Shared.Gear)

local StatService = require(script.Parent.StatService)

local A = Config.AntiCheat
local R = Config.Ride

local FASTEST_CAR = 0
for _, car in Gear.Cars do
    FASTEST_CAR = math.max(FASTEST_CAR, car.MaxSpeed or 0)
end
local FASTEST_RIDE = 0
for _, kind in R.Kinds do
    FASTEST_RIDE = math.max(FASTEST_RIDE, kind.MaxSpeed or 0)
end

local MovementGuard = {}

local tracks = {} -- [player] = { Position?, At, GraceUntil, SuspectUntil, Strikes }

local function trackOf(player)
    local track = tracks[player]
    if not track then
        track = { At = 0, GraceUntil = 0, SuspectUntil = 0, Strikes = 0 }
        tracks[player] = track
    end
    return track
end

local function speedLimit(player, humanoid)
    if humanoid.SeatPart then
        return FASTEST_CAR
    end
    local ok, walk = pcall(StatService.get, player, "WalkSpeed")
    walk = if ok and type(walk) == "number" then walk else 16
    return math.max(walk + (R.MinOverWalk or 0), FASTEST_RIDE)
end

local function flat(vector)
    return Vector3.new(vector.X, 0, vector.Z)
end

-- Back to the last good place: out of the seat first (a car would carry them on).
local function snapBack(character, humanoid, root, position)
    if humanoid.SeatPart then
        local weld = humanoid.SeatPart:FindFirstChild("SeatWeld")
        if weld then
            weld:Destroy()
        end
        humanoid.Sit = false
    end
    root.AssemblyLinearVelocity = Vector3.zero
    character:PivotTo(CFrame.new(position) * root.CFrame.Rotation)
end

local function check(player, track, now)
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 then
        track.Position = nil
        return
    end
    local position = root.Position
    if not track.Position or now < track.GraceUntil then
        track.Position, track.At = position, now
        return
    end
    local moved = flat(position - track.Position).Magnitude
    if moved < 0.05 then
        return -- standing still (or a frozen client): the time counts on from the last move
    end
    local elapsed = math.min(now - track.At, A.MaxGapSeconds)
    local allowed = speedLimit(player, humanoid) * A.SpeedSlack * elapsed + A.FreeStuds
    if moved <= allowed then
        track.Position, track.At = position, now
        return
    end
    track.Strikes += 1
    track.SuspectUntil = now + A.SuspectSeconds
    track.At = now
    warn(string.format("[MovementGuard] %s moved %.0f studs in %.1f s (allowed %.0f), strike %d: put back",
        player.Name, moved, elapsed, allowed, track.Strikes))
    snapBack(character, humanoid, root, track.Position)
end

function MovementGuard.trusted(player): boolean
    local track = tracks[player]
    return not track or os.clock() >= track.SuspectUntil
end

function MovementGuard.near(player, position: Vector3, distance: number): boolean
    if not MovementGuard.trusted(player) then
        return false
    end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    return root ~= nil and (root.Position - position).Magnitude <= distance
end

function MovementGuard.allow(player, seconds)
    local track = trackOf(player)
    track.GraceUntil = math.max(track.GraceUntil, os.clock() + (seconds or A.GraceSeconds))
end

function MovementGuard.start()
    local function watch(player)
        trackOf(player)
        player.CharacterAdded:Connect(function()
            -- a new character starts at a spawn: no jump from where the old one was
            local track = trackOf(player)
            track.Position = nil
            MovementGuard.allow(player)
        end)
    end
    Players.PlayerAdded:Connect(watch)
    for _, player in Players:GetPlayers() do
        watch(player)
    end
    Players.PlayerRemoving:Connect(function(player)
        tracks[player] = nil
    end)
    task.spawn(function()
        while true do
            task.wait(A.CheckSeconds)
            local now = os.clock()
            for player, track in tracks do
                if player.Parent then
                    local ok, err = pcall(check, player, track, now)
                    if not ok then
                        warn("[MovementGuard] " .. tostring(err))
                    end
                end
            end
        end
    end)
end

return MovementGuard
