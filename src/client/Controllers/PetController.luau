--!nonstrict
--[[
    PetController - draws every player's pet (player attribute Pet, set by CosmeticService)
    on this client. The pets are local parts, so the server moves nothing and they follow
    smoothly at any ping.

    Each pet trails its owner a little behind and to the side, faces where it goes, hops
    while walking (ground pets) or bobs at shoulder height (Flying pets), flaps its wings
    (parts with attribute Flap) and wags its tail (Wag). Pets far from the camera update a
    few times a second only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gear = require(Shared:WaitForChild("Gear"))
local PetModels = require(Shared:WaitForChild("PetModels"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local PetController = {}

local FAR = 220 -- studs from the camera: update less often
local OFFSET = Vector3.new(2.6, 0, 3.2) -- behind and to the right of the owner
local SMOOTH = 9

local folder
local pets = {} -- [player] = { Model, Parts, Rel, Item, Position, Yaw, Height }
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude
ray.IgnoreWater = true

local function remove(player)
    local pet = pets[player]
    if pet then
        pet.Model:Destroy()
        pets[player] = nil
    end
end

local function build(player)
    remove(player)
    local item = Gear.byId[player:GetAttribute("Pet") or ""]
    if not item or item.Slot ~= "Pet" or item.None then
        return
    end
    local model = PetModels.build(item.Look)
    model.Name = "Pet_" .. player.UserId
    local root = model.PrimaryPart
    local parts, rel, flap, wag, hinge, orbit = {}, {}, {}, {}, {}, {}
    for _, child in model:GetDescendants() do
        if child:IsA("BasePart") then
            table.insert(parts, child)
            table.insert(rel, root.CFrame:ToObjectSpace(child.CFrame))
            flap[#parts] = child:GetAttribute("Flap")
            wag[#parts] = child:GetAttribute("Wag") == true
            -- Hinge: the point (in the part's space) a wing / tail turns around; Orbit: circles the pet
            local pivot = child:GetAttribute("Hinge")
            if typeof(pivot) == "Vector3" then
                hinge[#parts] = { CFrame.new(pivot), CFrame.new(-pivot) }
            end
            orbit[#parts] = child:GetAttribute("Orbit")
        end
    end
    model.Parent = folder
    pets[player] = {
        Model = model,
        Parts = parts,
        Rel = rel,
        Flap = flap,
        Wag = wag,
        Hinge = hinge,
        Orbit = orbit,
        Item = item,
        Height = model:GetAttribute("Height") or 1,
        Phase = math.random() * 10,
    }
end

local function watch(player)
    player:GetAttributeChangedSignal("Pet"):Connect(function()
        build(player)
    end)
    build(player)
end

local frame = 0
local function step(dt)
    frame += 1
    local camera = Workspace.CurrentCamera
    local eye = camera and camera.CFrame.Position or Vector3.zero
    local now = os.clock()
    local allParts, allCFrames = {}, {}
    for player, pet in pets do
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not root or not humanoid then
            continue
        end
        local far = (root.Position - eye).Magnitude > FAR
        if far and frame % 6 ~= 0 then
            continue
        end
        local step = if far then dt * 6 else dt
        local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
        local facing = if flat.Magnitude > 0.01 then CFrame.lookAt(Vector3.zero, flat.Unit) else CFrame.identity
        local feet = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
        local goal = root.Position + facing:VectorToWorldSpace(OFFSET)
        local speed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
        local t = now + pet.Phase

        local height
        if pet.Item.Flying then
            height = feet + 3.6 + math.sin(t * 2.2) * 0.35
        else
            -- stand on whatever is under the pet (stairs, kerbs), never far below the owner
            ray.FilterDescendantsInstances = { folder, character }
            local hit = Workspace:Raycast(Vector3.new(goal.X, feet + 3, goal.Z), Vector3.new(0, -7, 0), ray)
            local ground = if hit then hit.Position.Y else feet
            local hop = if speed > 1 then math.abs(math.sin(t * 9)) * 0.55 else 0
            height = ground + pet.Height + hop
        end
        goal = Vector3.new(goal.X, height, goal.Z)

        local position = pet.Position or goal
        if (position - goal).Magnitude > 60 then
            position = goal -- teleported: jump there
        end
        local alpha = 1 - math.exp(-SMOOTH * step)
        position = position:Lerp(goal, alpha)
        local moving = goal - position
        local yaw = pet.Yaw or 0
        local direction = if Vector3.new(moving.X, 0, moving.Z).Magnitude > 0.3 then Vector3.new(moving.X, 0, moving.Z).Unit else flat
        if direction.Magnitude > 0.01 then
            local target = math.atan2(-direction.X, -direction.Z)
            local delta = (target - yaw + math.pi) % (2 * math.pi) - math.pi
            yaw += delta * math.min(alpha * 1.4, 1)
        end
        pet.Position, pet.Yaw = position, yaw

        local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
        if not pet.Item.Flying and speed > 1 then
            base *= CFrame.Angles(math.sin(t * 9) * 0.08, 0, 0)
        end
        local flap = math.sin(t * (if pet.Item.Flying then 11 else 4)) * (if pet.Item.Flying then 0.55 else 0.15)
        local wag = math.sin(t * 7) * 0.35
        for index, part in pet.Parts do
            local cframe = base * pet.Rel[index]
            local side = pet.Flap[index]
            if side or pet.Wag[index] then
                local turn = if side then CFrame.Angles(0, 0, side * flap) else CFrame.Angles(0, wag, 0)
                local pivot = pet.Hinge[index]
                cframe = if pivot then cframe * pivot[1] * turn * pivot[2] else cframe * turn
            elseif pet.Orbit[index] then
                cframe = base * CFrame.Angles(0, t * pet.Orbit[index], 0) * pet.Rel[index]
            end
            table.insert(allParts, part)
            table.insert(allCFrames, cframe)
        end
    end
    if #allParts > 0 then
        Workspace:BulkMoveTo(allParts, allCFrames, Enum.BulkMoveMode.FireCFrameChanged)
    end
end

function PetController.start()
    folder = Instance.new("Folder")
    folder.Name = "Pets"
    folder.Parent = Workspace
    for _, player in Players:GetPlayers() do
        watch(player)
    end
    Players.PlayerAdded:Connect(watch)
    Players.PlayerRemoving:Connect(remove)
    RunService.RenderStepped:Connect(FrameBudget.wrap("Pet", step))
end

return PetController
