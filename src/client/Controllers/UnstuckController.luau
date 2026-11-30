--!nonstrict
--[[
    UnstuckController - frees the local character when it ends up inside something solid:
    a desk bought from the pad it stands on, a bench or a chair it was put into (a ride
    ending, a teleport). Every few frames: if the player is trying to walk but the character
    does not move and its torso overlaps a solid part, it is moved to the nearest free spot
    around it. Walking into a wall is not "stuck": the torso box is a little smaller than the
    character, so touching a wall never counts.

        UnstuckController.free()   -- check right now (after something was built here)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UnstuckController = {}

local player = Players.LocalPlayer
local CHECK_EVERY = 0.2 -- seconds between checks
local STUCK_AFTER = 0.6 -- trying to walk but not moving for this long
local BODY = Vector3.new(1.6, 3.6, 0.9) -- a bit inside the torso + legs, so touching is fine
local SEARCH = { 2, 3.5, 5, 7, 9, 12 } -- rings (studs) searched for a free spot
local DIRECTIONS = 12

local params = OverlapParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local function parts()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and root and humanoid.Health > 0 and not humanoid.Sit and not root.Anchored then
        return character, humanoid, root
    end
    return nil
end

-- The body box around the root, lifted so the feet do not touch the floor.
local function bodyAt(root, position)
    local hip = root.Size.Y / 2
    return CFrame.new(position + Vector3.new(0, BODY.Y / 2 - hip + 0.3, 0)) * (root.CFrame - root.Position)
end

local function blocked(character, root, position)
    params.FilterDescendantsInstances = { character }
    for _, part in Workspace:GetPartBoundsInBox(bodyAt(root, position), BODY, params) do
        if part.CanCollide and part.Transparency < 1 then
            return true
        end
    end
    return false
end

-- Somewhere near with room for the character and floor under it.
local function freeSpot(character, humanoid, root)
    local from = root.Position
    local ray = RaycastParams.new()
    ray.FilterType = Enum.RaycastFilterType.Exclude
    ray.FilterDescendantsInstances = { character }
    for _, distance in SEARCH do
        for i = 0, DIRECTIONS - 1 do
            local angle = i / DIRECTIONS * math.pi * 2
            local spot = from + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
            if not blocked(character, root, spot) then
                -- floor within a short drop, so the character is never put over an edge
                local hit = Workspace:Raycast(spot + Vector3.new(0, 1, 0), Vector3.new(0, -6, 0), ray)
                if hit then
                    return Vector3.new(spot.X, hit.Position.Y + humanoid.HipHeight + root.Size.Y / 2 + 0.2, spot.Z)
                end
            end
        end
    end
    return nil
end

function UnstuckController.free(): boolean
    local character, humanoid, root = parts()
    if not character or not blocked(character, root, root.Position) then
        return false
    end
    local spot = freeSpot(character, humanoid, root)
    if not spot then
        return false
    end
    character:PivotTo(CFrame.new(spot) * (root.CFrame - root.Position))
    root.AssemblyLinearVelocity = Vector3.zero
    return true
end

function UnstuckController.start()
    local stuckFor, wait = 0, 0
    local last = nil
    RunService.Heartbeat:Connect(function(dt)
        wait += dt
        if wait < CHECK_EVERY then
            return
        end
        local step = wait
        wait = 0
        local character, humanoid, root = parts()
        if not character then
            stuckFor, last = 0, nil
            return
        end
        local position = root.Position
        local moved = if last then (Vector3.new(position.X, 0, position.Z) - Vector3.new(last.X, 0, last.Z)).Magnitude else 1
        last = position
        if humanoid.MoveDirection.Magnitude > 0.1 and humanoid.WalkSpeed > 0 and moved < 0.15 then
            stuckFor += step
        else
            stuckFor = 0
        end
        if stuckFor >= STUCK_AFTER then
            stuckFor = 0
            UnstuckController.free()
        end
    end)
end

return UnstuckController
