--!nonstrict
--[[
    AreaGateService - the map opens per company. A player may only be in the areas their
    company (or, in a party, the owner's company) has opened (CompanyService.unlockedAreas:
    level + purchase in the computer's Areas page). The client draws glowing walls on the
    borders (AreaGateController); this server check is the real rule: anyone found in a
    closed area is put back where they last were allowed (or at their office). A border
    street belongs to the open side up to the wall on its far kerb (CityAreas.allowedAt).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local CityAreas = require(Shared.CityAreas)
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local CompanyService = require(script.Parent.CompanyService)
local DataService = require(script.Parent.DataService)
local MovementGuard = require(script.Parent.MovementGuard)

local K = Locale.token
local CHECK_SECONDS = 1

local AreaGateService = {}

local lastGood = {} -- [player] = CFrame
local lastNote = {}
local areaById = {}
for _, area in Config.Company.Areas do
    areaById[area.Id] = area
end

local function allowed(player, position)
    if player:GetAttribute("DevLevel") and RunService:IsStudio() then
        return true
    end
    local ok, areas = pcall(CompanyService.unlockedAreas, player)
    return not ok or CityAreas.allowedAt(position, areas)
end

local function moveBack(player, root)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local target = lastGood[player]
    if not target then
        require(script.Parent.PlotService).teleportHome(player)
        return
    end
    local seat = humanoid and humanoid.SeatPart
    local vehicle = seat and seat:FindFirstAncestorWhichIsA("Model")
    if vehicle and vehicle ~= character then
        -- turn the car around towards the open side
        local back = target.Position + Vector3.new(0, 2, 0)
        local look = (target.Position - root.Position) * Vector3.new(1, 0, 1)
        if look.Magnitude < 0.1 then
            look = Vector3.new(0, 0, 1)
        end
        for _, part in vehicle:GetDescendants() do
            if part:IsA("BasePart") then
                part.AssemblyLinearVelocity = Vector3.zero
                part.AssemblyAngularVelocity = Vector3.zero
            end
        end
        MovementGuard.allow(player)
        vehicle:PivotTo(CFrame.lookAlong(back, look.Unit))
    else
        MovementGuard.allow(player)
        character:PivotTo(target + Vector3.new(0, 0.5, 0))
    end
end

function AreaGateService.start()
    Players.PlayerRemoving:Connect(function(player)
        lastGood[player] = nil
        lastNote[player] = nil
    end)
    task.spawn(function()
        while true do
            task.wait(CHECK_SECONDS)
            for _, player in Players:GetPlayers() do
                local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                if root and DataService.get(player) and root.Position.Y > 200 then
                    local areaId = CityAreas.at(root.Position)
                    if allowed(player, root.Position) then
                        lastGood[player] = root.CFrame
                    else
                        moveBack(player, root)
                        if not lastNote[player] or os.clock() - lastNote[player] > 4 then
                            lastNote[player] = os.clock()
                            local area = areaById[areaId]
                            Remotes.get("Notify"):FireClient(player, K("gate.locked", { area = K("area." .. areaId), level = area and area.UnlockLevel or 1 }))
                        end
                    end
                end
            end
        end
    end)
end

return AreaGateService
