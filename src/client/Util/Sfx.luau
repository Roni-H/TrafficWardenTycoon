--!nonstrict
--[[
    Sfx - short UI sounds (Config.Sounds). Respects the Sounds setting.
        Sfx.play("Click")  -- names: Click, Select, Swipe, Shutter, Notify, Success, Error, Send
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Settings = require(script.Parent:WaitForChild("Settings"))

local VOLUMES = { Cash = 0.5, LevelUp = 0.55, Click = 0.35, Select = 0.4, Swipe = 0.35, Shutter = 0.6, Notify = 0.45, Success = 0.5, Error = 0.45, Send = 0.4 }

local Sfx = {}

-- Sound groups the phone's volume sliders control (AudioController sets their volume):
-- Music, Effects (UI sounds) and Ambience (city, stadium).
function Sfx.group(name)
    local group = SoundService:FindFirstChild(name)
    if not group then
        group = Instance.new("SoundGroup")
        group.Name = name
        group.Parent = SoundService
    end
    return group
end

local folder = Instance.new("Folder")
folder.Name = "UiSounds"
folder.Parent = SoundService
local sounds = {}
for name, id in Config.Sounds do
    local sound = Instance.new("Sound")
    sound.Name = name
    sound.SoundId = id
    sound.Volume = VOLUMES[name] or 0.4
    sound.SoundGroup = Sfx.group("Effects")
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

-- Same sound at another pitch (combo chimes climb with every correct call in a row).
-- volume (optional) replaces the sound's own volume, e.g. soft typing blips.
function Sfx.playPitched(name, speed, volume)
    if not Settings.get("Sounds") then
        return
    end
    local sound = sounds[name]
    if not sound then
        return
    end
    local copy = sound:Clone()
    copy.PlaybackSpeed = speed
    if volume then
        copy.Volume = volume
    end
    copy.Parent = folder
    copy:Play()
    copy.Ended:Once(function()
        copy:Destroy()
    end)
    task.delay(6, function()
        if copy.Parent then
            copy:Destroy()
        end
    end)
end
return Sfx
