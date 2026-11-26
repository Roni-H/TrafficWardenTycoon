--!nonstrict
--[[
    UiBus - lets client controllers talk to each other without requiring each other.

    Actions (one handler each):
        UiBus.register("ToggleTablet", fn)   -- the controller that owns it
        UiBus.call("ToggleTablet", ...)      -- anyone (no-op if nobody registered yet)
    Shared UI state (many observers):
        UiBus.set("PropertyInRange", true)
        UiBus.get("PropertyInRange")
        UiBus.observe("PropertyInRange", function(value) ... end) -- also called now

    Known actions:  TogglePhone, OpenComputer(sectionId?), ToggleTablet, CallCar,
                    OpenInspect(plate), Spotlight(guiObject?, textToken?)
    Known state:    PropertyInRange (bool), HasCar (bool), PhoneOpen, ComputerOpen,
                    TabletOpen, InspectOpen (bools)
]]

local UiBus = {}

local handlers = {}
local values = {}
local observers = {}

function UiBus.register(name, fn)
    handlers[name] = fn
end

function UiBus.call(name, ...)
    local fn = handlers[name]
    if fn then
        return fn(...)
    end
    return nil
end

function UiBus.has(name)
    return handlers[name] ~= nil
end

function UiBus.get(key)
    return values[key]
end

function UiBus.set(key, value)
    if values[key] == value then
        return
    end
    values[key] = value
    for _, callback in observers[key] or {} do
        task.spawn(callback, value)
    end
end

function UiBus.observe(key, callback)
    observers[key] = observers[key] or {}
    table.insert(observers[key], callback)
    task.spawn(callback, values[key])
end

return UiBus
