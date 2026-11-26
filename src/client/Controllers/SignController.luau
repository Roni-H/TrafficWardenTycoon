--!nonstrict
--[[
    SignController - makes the parking signs in the map readable. The sign boards in
    Workspace.Map.Signs are small (2.6 x 3.6 studs) and their translated line ("PAID",
    "NO PARKING", ...) had a fixed 8 px text size. On the client only (the map itself is not
    changed) every board is scaled up by Config.Signs.BoardScale, keeping its bottom edge on
    the pole, and every text on it fills its row (TextScaled, up to Config.Signs.MaxTextSize).

    The map in Studio is already baked this way (boards carry the attribute Scaled = true),
    so normally there is nothing to do here; this only catches boards added later.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local SignController = {}

local done = setmetatable({}, { __mode = "k" })

local function fixLabels(board)
    for _, label in board:GetDescendants() do
        if label:IsA("TextLabel") then
            label.TextScaled = true
            label.TextWrapped = true
            local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
            if not constraint then
                constraint = Instance.new("UITextSizeConstraint")
                constraint.Parent = label
            end
            constraint.MinTextSize = 6
            constraint.MaxTextSize = Config.Signs.MaxTextSize
        end
    end
end

-- The map streams in and out, so a board can arrive (again, as a new part) at any time.
local function fixBoard(board)
    if not board:IsA("BasePart") or board.Name ~= "Board" or done[board] then
        return
    end
    done[board] = true
    if board:GetAttribute("Scaled") then
        return -- baked into the map already
    end
    local scale = Config.Signs.BoardScale
    local old = board.Size
    local new = Vector3.new(old.X * scale, old.Y * scale, old.Z)
    -- grow upwards from the bottom edge, so the board still sits on its pole
    board.Size = new
    board.CFrame = board.CFrame * CFrame.new(0, (new.Y - old.Y) / 2, 0)
    fixLabels(board)
end

function SignController.start()
    task.spawn(function()
        local map = Workspace:WaitForChild("Map", 30)
        local signs = map and map:WaitForChild("Signs", 30)
        if not signs then
            return
        end
        signs.DescendantAdded:Connect(function(descendant)
            if descendant.Name == "Board" then
                task.defer(fixBoard, descendant) -- its SurfaceGuis come right after it
            end
        end)
        for index, descendant in signs:GetDescendants() do
            if descendant.Name == "Board" then
                fixBoard(descendant)
            end
            if index % 400 == 0 then
                task.wait()
            end
        end
    end)
end

return SignController
