--!nonstrict
--[[
    CharacterLock - keeps the local character standing still while a full-screen mode runs
    (build mode, the intro), without the PlayerModule: Studio and the live game now run the
    default controls inside the engine, so PlayerModule:GetControls():Disable() is gone.

        CharacterLock.lock("Build")     -- any number of reasons; the character stays still
        CharacterLock.unlock("Build")   -- ... until the last one is released
        CharacterLock.isLocked()

    While locked: WalkSpeed 0, no jumping, no turning. A WalkSpeed the server sends meanwhile
    (an upgrade bought in build mode) is remembered and put back on unlock instead of letting
    the character walk off. RideController checks isLocked() and stops driving.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CharacterLock = {}

local player = Players.LocalPlayer
local reasons = {} -- [reason] = true
local saved = nil -- { Humanoid, WalkSpeed, JumpHeight, JumpPower, AutoRotate }
local watch = nil

local function anyReason()
    return next(reasons) ~= nil
end

local function humanoidOf()
    local character = player.Character
    return character and character:FindFirstChildOfClass("Humanoid")
end

local function hold()
    local humanoid = humanoidOf()
    if not humanoid then
        return
    end
    if not saved or saved.Humanoid ~= humanoid then
        saved = {
            Humanoid = humanoid,
            WalkSpeed = humanoid.WalkSpeed,
            JumpHeight = humanoid.JumpHeight,
            JumpPower = humanoid.JumpPower,
            AutoRotate = humanoid.AutoRotate,
        }
    elseif humanoid.WalkSpeed > 0 then
        saved.WalkSpeed = humanoid.WalkSpeed -- the server changed it meanwhile
    end
    humanoid.WalkSpeed = 0
    humanoid.JumpHeight = 0
    humanoid.JumpPower = 0
    humanoid.AutoRotate = false
    humanoid.Jump = false
end

local function release()
    if watch then
        watch:Disconnect()
        watch = nil
    end
    local humanoid = humanoidOf()
    if saved and humanoid == saved.Humanoid then
        humanoid.WalkSpeed = humanoid:GetAttribute("BaseWalkSpeed") or saved.WalkSpeed
        humanoid.JumpHeight = saved.JumpHeight
        humanoid.JumpPower = saved.JumpPower
        humanoid.AutoRotate = saved.AutoRotate
    end
    saved = nil
end

function CharacterLock.lock(reason: string)
    reasons[reason] = true
    hold()
    if not watch then
        -- before physics every frame: nothing the server or another script set gets to move us
        watch = RunService.PreSimulation:Connect(function()
            if anyReason() then
                hold()
            end
        end)
    end
end

function CharacterLock.unlock(reason: string)
    reasons[reason] = nil
    if not anyReason() then
        release()
    end
end

function CharacterLock.isLocked(): boolean
    return anyReason()
end

return CharacterLock
