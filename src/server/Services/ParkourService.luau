--!nonstrict
--[[
    ParkourService - the Sky Runner climb up the Midtown towers (Config.Parkour).

    The course lives in Studio (Workspace.Map.Landmarks.SkyRunner); code finds it by tags:
      ParkourStart       touching it starts the clock
      ParkourCheckpoint  attribute Index 1..Config.Parkour.Checkpoints: your restart point
      ParkourExit        where "leave" puts you (next to the start, so it doesn't restart the clock)
      ParkourFinish      the trophy on top. Counts only after the last checkpoint and at
                         least MinSeconds after the start (so a teleport or a fling isn't a climb)

    The first climb is an achievement (TaskService "SkyRunner", money) and gives
    FirstReward (income minutes + the exclusive Sky Eagle pet, Sky Runner nametag, trail and
    aura) and the badge when BadgeId is set. Later climbs pay RepeatCash at most every
    RepeatCooldownMinutes. data.Parkour = { Runs, Best (seconds), RewardAt }.

    Remote "Parkour" tells the client ("start", "checkpoint", "finish", "leave") for the
    timer. ParkourAction("checkpoint" | "leave") moves the warden back to their last
    checkpoint / down to the start.
]]

local BadgeService = game:GetService("BadgeService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local MovementGuard = require(script.Parent.MovementGuard)
local GameEvents = require(script.Parent.Parent.GameEvents)
local MonetizationService = require(script.Parent.MonetizationService)

local P = Config.Parkour
local K = Locale.token

local ParkourService = {}

local runs = {} -- [player] = { Started = os.clock()?, Checkpoint = 0 }
local lastTouch = {} -- [player] = { [part] = os.clock() }
local lastTeleport = {} -- [player] = os.clock()

local function playerFrom(hit)
    local character = hit and hit.Parent
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return nil
    end
    local player = Players:GetPlayerFromCharacter(character)
    return if player and DataService.get(player) then player else nil
end

local function debounce(player, part, seconds)
    local now = os.clock()
    lastTouch[player] = lastTouch[player] or {}
    if lastTouch[player][part] and now - lastTouch[player][part] < seconds then
        return false
    end
    lastTouch[player][part] = now
    return true
end

local function runOf(player)
    runs[player] = runs[player] or { Checkpoint = 0 }
    return runs[player]
end

local function tell(player, kind, info)
    Remotes.get("Parkour"):FireClient(player, kind, info or {})
end

local function partWith(tag, index)
    for _, part in CollectionService:GetTagged(tag) do
        if part:IsA("BasePart") and (index == nil or part:GetAttribute("Index") == index) then
            return part
        end
    end
    return nil
end

local function moveTo(player, part)
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root or not part then
        return false
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.SeatPart then
        humanoid.Sit = false
        task.wait()
    end
    MovementGuard.allow(player)
    root.AssemblyLinearVelocity = Vector3.zero
    -- sensors carry a Spawn attribute (the floor point to stand on); pads use their top
    local spawn = part:GetAttribute("Spawn")
    local position = if typeof(spawn) == "Vector3" then spawn + Vector3.new(0, 3.5, 0) else part.Position + Vector3.new(0, part.Size.Y / 2 + 3.5, 0)
    character:PivotTo(CFrame.new(position) * part.CFrame.Rotation)
    return true
end

local function onStart(player)
    local run = runOf(player)
    run.Started = os.clock()
    run.Checkpoint = 0
    tell(player, "start", { Total = P.Checkpoints })
end

local function onCheckpoint(player, part)
    local index = part:GetAttribute("Index")
    local run = runOf(player)
    if type(index) ~= "number" or not run.Started or index <= run.Checkpoint then
        return
    end
    run.Checkpoint = index
    tell(player, "checkpoint", { Index = index, Total = P.Checkpoints, Seconds = os.clock() - run.Started })
end

local function onFinish(player)
    local run = runOf(player)
    local data = DataService.get(player)
    if not run.Started or not data then
        return
    end
    local seconds = os.clock() - run.Started
    if run.Checkpoint < P.Checkpoints or seconds < P.MinSeconds then
        return -- not a real climb from the bottom
    end
    run.Started = nil
    run.Checkpoint = 0
    data.Parkour = data.Parkour or { Runs = 0, Best = 0, RewardAt = 0 }
    local record = data.Parkour
    local first = (record.Runs or 0) == 0
    record.Runs = (record.Runs or 0) + 1
    local best = (record.Best or 0) == 0 or seconds < record.Best
    if best then
        record.Best = math.floor(seconds * 10 + 0.5) / 10
    end
    if first then
        MonetizationService.grantRewards(player, P.FirstReward, "parkour.first_reward")
        if P.BadgeId > 0 then
            task.spawn(pcall, BadgeService.AwardBadge, BadgeService, player.UserId, P.BadgeId)
        end
    elseif os.time() - (record.RewardAt or 0) >= P.RepeatCooldownMinutes * 60 then
        record.RewardAt = os.time()
        MonetizationService.grantRewards(player, { Cash = P.RepeatCash }, "parkour.repeat_reward")
    end
    if first then
        record.RewardAt = os.time()
        Remotes.get("Notify"):FireAllClients(K("parkour.first_all", { player = player.DisplayName }))
    end
    tell(player, "finish", { Seconds = seconds, Best = record.Best, First = first, NewBest = best })
    GameEvents.fire("ParkourFinished", player, seconds)
end

local function watch(part, handler, seconds)
    if not part:IsA("BasePart") then
        return
    end
    part.Touched:Connect(function(hit)
        local player = playerFrom(hit)
        if player and debounce(player, part, seconds) then
            handler(player, part)
        end
    end)
end

-- true while the player is on a timed Sky Runner run (RideService keeps boards off it).
function ParkourService.isRunning(player): boolean
    local run = runs[player]
    return run ~= nil and run.Started ~= nil
end

function ParkourService.start()
    for tag, entry in {
        ParkourStart = { onStart, 2 },
        ParkourCheckpoint = { onCheckpoint, 1 },
        ParkourFinish = { onFinish, 3 },
    } do
        for _, part in CollectionService:GetTagged(tag) do
            watch(part, entry[1], entry[2])
        end
        CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
            watch(part, entry[1], entry[2])
        end)
    end

    -- the "back to the street" prompt on the summit
    local function watchPrompt(prompt)
        if prompt:IsA("ProximityPrompt") then
            prompt.Triggered:Connect(function(player)
                runs[player] = nil
                tell(player, "leave")
                moveTo(player, partWith("ParkourExit") or partWith("ParkourStart"))
            end)
        end
    end
    for _, prompt in CollectionService:GetTagged("ParkourReturn") do
        watchPrompt(prompt)
    end
    CollectionService:GetInstanceAddedSignal("ParkourReturn"):Connect(watchPrompt)

    Remotes.getFunction("ParkourAction").OnServerInvoke = function(player, action)
        local now = os.clock()
        if lastTeleport[player] and now - lastTeleport[player] < P.TeleportCooldown then
            return { ok = false, reason = K("code.wait") }
        end
        local run = runs[player]
        if action == "checkpoint" then
            if not run or not run.Started then
                return { ok = false, reason = K("reason.invalid") }
            end
            lastTeleport[player] = now
            local target = if run.Checkpoint > 0 then partWith("ParkourCheckpoint", run.Checkpoint) else partWith("ParkourStart")
            return { ok = moveTo(player, target) }
        elseif action == "leave" then
            lastTeleport[player] = now
            runs[player] = nil
            tell(player, "leave")
            return { ok = moveTo(player, partWith("ParkourExit") or partWith("ParkourStart")) }
        end
        return { ok = false, reason = K("reason.invalid") }
    end

    Players.PlayerRemoving:Connect(function(player)
        runs[player] = nil
        lastTouch[player] = nil
        lastTeleport[player] = nil
    end)
end

return ParkourService
