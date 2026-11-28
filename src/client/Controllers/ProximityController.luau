--!nonstrict
--[[
    ProximityController - world labels that only show when the player is right next to them.

    A BillboardGui tagged NearBillboard (CollectionService) is shown while this player's
    character is within its attribute NearDistance (studs) of the part it hangs on (Adornee,
    or the parent part), measured to the part's nearest side, not its centre. The server
    decides whether there is anything to show with the attribute Active (missing = true) and
    leaves Enabled to this controller.

    Used for the plot owner tags (PlotService, about 2 m) and the Richest Player sign
    (LeaderboardService, about 1-2 m), which used to fill the screen from across the park.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local TAG = "NearBillboard"
local UPDATE_SECONDS = 0.15
local DEFAULT_DISTANCE = 7

local ProximityController = {}

-- Distance from a point to the nearest point of a part's box.
local function distanceToPart(part, point)
    local localPoint = part.CFrame:PointToObjectSpace(point)
    local half = part.Size / 2
    local clamped = Vector3.new(
        math.clamp(localPoint.X, -half.X, half.X),
        math.clamp(localPoint.Y, -half.Y, half.Y),
        math.clamp(localPoint.Z, -half.Z, half.Z)
    )
    return (localPoint - clamped).Magnitude
end

local function anchorOf(gui)
    local adornee = gui.Adornee
    if adornee and adornee:IsA("BasePart") then
        return adornee
    end
    local parent = gui.Parent
    return if parent and parent:IsA("BasePart") then parent else nil
end

function ProximityController.start()
    local player = Players.LocalPlayer
    local since = 0
    RunService.Heartbeat:Connect(FrameBudget.wrap("Proximity", function(dt)
        since += dt
        if since < UPDATE_SECONDS then
            return
        end
        since = 0
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local here = root and root.Position
        for _, gui in CollectionService:GetTagged(TAG) do
            if gui:IsA("BillboardGui") then
                local show = false
                local anchor = anchorOf(gui)
                if here and anchor and gui:GetAttribute("Active") ~= false then
                    show = distanceToPart(anchor, here) <= (gui:GetAttribute("NearDistance") or DEFAULT_DISTANCE)
                end
                if gui.Enabled ~= show then
                    gui.Enabled = show
                end
            end
        end
    end))
end

return ProximityController
