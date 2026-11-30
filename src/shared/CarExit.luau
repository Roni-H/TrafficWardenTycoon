--!nonstrict
--[[
    CarExit - where a character stands after getting out of a drivable car (Server/CarBuilder).
    Shared so the server (VehicleService) and the driver's own client (VehicleController, which
    owns the character's physics) pick the same spot.

    Tries beside the seat's door (seat attribute Exit), a little further out, the other side,
    behind and in front of the car: the first spot with ground under it, nothing solid in a
    character-sized box and nothing solid between the car and it (never through a wall). At
    the office the door side is often a wall or a garage bay.

        CarExit.spot(car, seat, character) -> (Vector3 root position, Vector3 look) | nil
        CarExit.isBeside(car, position)    -> true when position is outside the car's body
]]

local Workspace = game:GetService("Workspace")

local CarExit = {}

local STAND = 3 -- the root part's height above the ground
local BOX = Vector3.new(2.2, 4.6, 1.6) -- a standing character

-- The car's frame without its tilt, and its size (car attributes from CarBuilder).
local function frame(car)
    local chassis = car.PrimaryPart
    if not chassis then
        return nil
    end
    local flat = chassis.CFrame.LookVector * Vector3.new(1, 0, 1)
    local look = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
    return CFrame.lookAlong(chassis.Position, look), look,
        car:GetAttribute("HalfWidth") or 3.2, car:GetAttribute("FrontZ") or -7, car:GetAttribute("RearZ") or 7
end

function CarExit.isBeside(car, position: Vector3): boolean
    local level, _, halfWidth, front, rear = frame(car)
    if not level then
        return true
    end
    local here = level:PointToObjectSpace(position)
    return math.abs(here.X) > halfWidth + 1.2 or here.Z < front - 1.2 or here.Z > rear + 1.2
end

function CarExit.spot(car, seat, character)
    local level, look, halfWidth, front, rear = frame(car)
    if not level then
        return nil
    end
    local exit = seat:GetAttribute("Exit")
    local side = if typeof(exit) == "Vector3" and exit.X < 0 then -1 else 1
    local z = if typeof(exit) == "Vector3" then exit.Z else 0
    local spots = {
        Vector3.new(side * (halfWidth + 2.4), 0, z),
        Vector3.new(side * (halfWidth + 4), 0, z),
        Vector3.new(-side * (halfWidth + 2.4), 0, z),
        Vector3.new(-side * (halfWidth + 4), 0, z),
        Vector3.new(0, 0, rear + 3),
        Vector3.new(0, 0, front - 3),
    }
    local ignore = { car, character }
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    params.RespectCanCollide = true -- stand on the real ground, not on a decal-like piece
    local overlap = OverlapParams.new()
    overlap.FilterType = Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances = ignore
    overlap.RespectCanCollide = true
    local from = level.Position + Vector3.new(0, 1, 0)
    for _, offset in spots do
        local point = level:PointToWorldSpace(offset)
        local target = Vector3.new(point.X, from.Y, point.Z)
        local hit = Workspace:Raycast(point + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), params)
        -- never through a wall: the way from the car to the spot must be clear
        if hit and not Workspace:Raycast(from, target - from, params) then
            local stand = hit.Position + Vector3.new(0, STAND, 0)
            if #Workspace:GetPartBoundsInBox(CFrame.new(stand + Vector3.new(0, 0.4, 0)), BOX, overlap) == 0 then
                return stand, look
            end
        end
    end
    return nil
end

return CarExit
