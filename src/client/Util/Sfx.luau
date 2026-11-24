--!nonstrict
--[[
    Sfx - short UI sounds (Config.Sounds). Respects the Sounds setting.
        Sfx.play("Click")  -- names: Click, Select, Swipe, Shutter, Notify, Success, Error, Send
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Settings = require(script.Parent:WaitForChild("Settings"))

local VOLUMES = { Click = 0.35, Select = 0.4, Swipe = 0.35, Shutter = 0.6, Notify = 0.45, Success = 0.5, Error = 0.45, Send = 0.4 }

local Sfx = {}

local folder = Instance.new("Folder")
folder.Name = "UiSounds"
folder.Parent = SoundService
local sounds = {}
for name, id in Config.Sounds do
    local sound = Instance.new("Sound")
    sound.Name = name
    sound.SoundId = id
    sound.Volume = VOLUMES[name] or 0.4
    sound.Parent = folder
    sounds[name] = sound
end

local lastPlayed = {}

function Sfx.play(name)
    if not Settings.get("Sounds") then
        return
    end
    local sound = sounds[name]
    local now = os.clock()
    if not sound or (lastPlayed[name] and now - lastPlayed[name] < 0.05) then
        return
    end
    lastPlayed[name] = now
    SoundService:PlayLocalSound(sound)
end

return Sfx
