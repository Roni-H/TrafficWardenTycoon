--!nonstrict
--[[
    Waypoint - the player's single map waypoint, shared by the minimap, the big map and
    the phone's Kartta app.
        Waypoint.set(Vector2.new(x, z)) / Waypoint.set(nil)
        Waypoint.get() -> Vector2?
        Waypoint.Changed:Connect(function(position) ... end)
]]

local changedEvent = Instance.new("BindableEvent")

local Waypoint = { Changed = changedEvent.Event }
local position = nil

function Waypoint.get()
    return position
end

function Waypoint.set(newPosition)
    position = newPosition
    changedEvent:Fire(position)
end

return Waypoint
