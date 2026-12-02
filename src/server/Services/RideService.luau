--!nonstrict
--[[
    RideService - the warden's own skateboard and e-scooter (Config.Ride).

    RideToggle(kind | nil) -> { ok, reason?, riding? }: get on that board (or off with nil, or
    with the board you already ride). The server checks the level, that the warden is alive,
    not sitting in a car and not on a timed Sky Runner run, builds the board (Server/
    RideBuilder), welds it under the feet, raises HipHeight by the board's Lift and sets the
    character attribute "Riding" = kind. The rider's own client does the rest: the speed,
    momentum and steering (RideController, which owns the character's physics anyway) and
    the pose every client draws.

    The board comes off by itself when the warden sits down (a car), dies or starts a
    Sky Runner run.

    RideTrick(kind): the rider's client says it did a skateboard trick (every Config.Ride.Tricks
    .Every-th jump); the server checks it and sets the character attribute "RideTrick" =
    "<kind>:<n>" so every other client plays it too (Client/Ride/RideAnimator).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local RideBuilder = require(script.Parent.Parent.RideBuilder)

local K = Locale.token
local R = Config.Ride

local RideService = {}

local rides = {} -- [player] = { Kind, Model, Humanoid, HipHeight, Connections }
local lastToggle = {} -- [player] = os.clock()
local lastTrick = {} -- [player] = os.clock()
local trickCount = {} -- [player] = tricks so far (makes every attribute value new)

local function parkourRunning(player)
    local ok, running = pcall(function()
        return require(script.Parent.ParkourService).isRunning(player)
    end)
    return ok and running == true
end

local function dismount(player)
    local ride = rides[player]
    if not ride then
        return
    end
    rides[player] = nil
    for _, connection in ride.Connections do
        connection:Disconnect()
    end
    if ride.Model then
        ride.Model:Destroy()
    end
    local humanoid = ride.Humanoid
    if humanoid and humanoid.Parent then
        humanoid.HipHeight = ride.HipHeight
        local character = humanoid.Parent
        character:SetAttribute("Riding", nil)
        character:SetAttribute("RideTrick", nil)
    end
end

local function mount(player, kind)
    local spec = R.Kinds[kind]
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        return false, K("reason.invalid")
    end
    if humanoid.SeatPart then
        return false, K("ride.reason.seated")
    end
    if parkourRunning(player) then
        return false, K("ride.reason.parkour")
    end
    dismount(player)

    -- feet height under the root: R15 stands on HipHeight, R6 on its 2-stud legs
    local legs = if humanoid.RigType == Enum.HumanoidRigType.R15 then humanoid.HipHeight else 2
    local feet = -(root.Size.Y / 2 + legs)
    local model = RideBuilder.build(kind)
    local deck = model.PrimaryPart
    model:PivotTo(root.CFrame * CFrame.new(0, feet, 0))
    local weld = Instance.new("Weld")
    weld.Name = "RideWeld"
    weld.Part0 = root
    weld.Part1 = deck
    weld.C0 = CFrame.new(0, feet, 0) * deck.PivotOffset:Inverse()
    weld.Parent = deck
    model.Parent = character

    local ride = { Kind = kind, Model = model, Humanoid = humanoid, HipHeight = humanoid.HipHeight, Connections = {} }
    rides[player] = ride
    humanoid.HipHeight += spec.Lift
    character:SetAttribute("Riding", kind)
    table.insert(ride.Connections, humanoid.Seated:Connect(function(active)
        if active then
            dismount(player)
        end
    end))
    table.insert(ride.Connections, humanoid.Died:Connect(function()
        dismount(player)
    end))
    table.insert(ride.Connections, character.AncestryChanged:Connect(function(_, parent)
        if not parent then
            dismount(player)
        end
    end))
    return true
end

local function onToggle(player, kind)
    local now = os.clock()
    if lastToggle[player] and now - lastToggle[player] < R.CooldownSeconds then
        return { ok = false, reason = K("reason.wait") }
    end
    lastToggle[player] = now
    local current = rides[player]
    if kind == nil or (current and current.Kind == kind) then
        dismount(player)
        return { ok = true, riding = nil }
    end
    local spec = type(kind) == "string" and R.Kinds[kind]
    local data = DataService.get(player)
    if not spec or not data then
        return { ok = false, reason = K("reason.invalid") }
    end
    if (data.Level or 1) < spec.UnlockLevel then
        return { ok = false, reason = K("level.unlocks_at", { level = spec.UnlockLevel }) }
    end
    -- switching boards mid-roll: stop first (the client checks too; the velocity replicates
    -- from the rider's client, so allow a little slack for lag)
    if current then
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local velocity = root and root.AssemblyLinearVelocity or Vector3.zero
        if Vector3.new(velocity.X, 0, velocity.Z).Magnitude > R.SwitchMaxSpeed * 2 then
            return { ok = false, reason = K("ride.reason.moving") }
        end
    end
    local ok, reason = mount(player, kind)
    if not ok then
        return { ok = false, reason = reason }
    end
    return { ok = true, riding = kind }
end

-- The board's kind, or nil.
function RideService.ridingOf(player)
    local ride = rides[player]
    return ride and ride.Kind
end

function RideService.dismount(player)
    dismount(player)
end

local function onTrick(player, kind)
    local ride = rides[player]
    if not ride or ride.Kind ~= "Skateboard" or type(kind) ~= "string" or not table.find(R.Tricks.Kinds, kind) then
        return
    end
    local now = os.clock()
    if lastTrick[player] and now - lastTrick[player] < R.Tricks.MinSeconds then
        return
    end
    lastTrick[player] = now
    trickCount[player] = (trickCount[player] or 0) + 1
    local character = ride.Humanoid and ride.Humanoid.Parent
    if character then
        character:SetAttribute("RideTrick", kind .. ":" .. trickCount[player])
    end
end

function RideService.start()
    Remotes.getFunction("RideToggle").OnServerInvoke = onToggle
    Remotes.get("RideTrick").OnServerEvent:Connect(onTrick)
    Players.PlayerRemoving:Connect(function(player)
        dismount(player)
        lastToggle[player] = nil
        lastTrick[player] = nil
        trickCount[player] = nil
    end)
    -- a run up the Sky Runner towers is on foot
    task.spawn(function()
        while true do
            task.wait(1)
            for player in rides do
                if parkourRunning(player) then
                    dismount(player)
                end
            end
        end
    end)
end

return RideService
