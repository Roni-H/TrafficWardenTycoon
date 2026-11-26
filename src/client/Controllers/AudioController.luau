--!nonstrict
--[[
    AudioController - background music (a shuffled playlist of Config.Music), the stadium
    crowd and the level-up fanfare.

    Volumes: three SoundGroups (Sfx.group) follow the phone's sliders MusicVolume,
    EffectsVolume and AmbienceVolume (setting 1..11 = 0..100 %). The Sounds switch mutes all.
    Stadium crowd: heard only inside the stadium and up to Config.StadiumSoundRange studs
    (about 10 m) around it, fading out towards that edge; nowhere else in the city.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Util = script.Parent.Parent:WaitForChild("Util")
local Settings = require(Util:WaitForChild("Settings"))
local Sfx = require(Util:WaitForChild("Sfx"))

local AudioController = {}

local function enabled()
    return Settings.get("Sounds") ~= false
end

-- Slider value 1..11 -> 0..1
local function slider(key)
    local value = Settings.get(key) or Config.PlayerSettings[key].Default
    return math.clamp((value - 1) / 10, 0, 1)
end

function AudioController.start()
    local musicGroup, effectsGroup, ambienceGroup = Sfx.group("Music"), Sfx.group("Effects"), Sfx.group("Ambience")
    local function applyVolumes()
        local on = enabled()
        musicGroup.Volume = if on then slider("MusicVolume") else 0
        effectsGroup.Volume = if on then slider("EffectsVolume") else 0
        ambienceGroup.Volume = if on then slider("AmbienceVolume") else 0
    end
    Settings.Changed:Connect(function(key)
        if key == "Sounds" or key == "MusicVolume" or key == "EffectsVolume" or key == "AmbienceVolume" then
            applyVolumes()
        end
    end)
    applyVolumes()

    -- Music: shuffled, never the same track twice in a row --------------------------------
    local music = Instance.new("Sound")
    music.Name = "Music"
    music.Volume = 0
    music.SoundGroup = musicGroup
    music.Parent = SoundService
    local order, position, last = {}, 0, nil
    local function nextTrack()
        position += 1
        if position > #order then
            order = table.clone(Config.Music)
            for i = #order, 2, -1 do
                local j = math.random(i)
                order[i], order[j] = order[j], order[i]
            end
            if order[1] == last and #order > 1 then
                order[1], order[#order] = order[#order], order[1]
            end
            position = 1
        end
        last = order[position]
        return last
    end
    task.spawn(function()
        task.wait(2) -- let the intro start first
        while true do
            if enabled() and slider("MusicVolume") > 0 then
                music.SoundId = nextTrack()
                music.TimePosition = 0
                music:Play()
                TweenService:Create(music, TweenInfo.new(4), { Volume = Config.MusicVolume }):Play()
                local started = os.clock()
                repeat
                    task.wait(1)
                until not music.IsPlaying or not enabled() or (music.TimeLength > 0 and os.clock() - started > music.TimeLength + 2)
                TweenService:Create(music, TweenInfo.new(2.5), { Volume = 0 }):Play()
                task.wait(2.5)
                music:Stop()
                task.wait(3) -- a short breath between tracks
            else
                music:Stop()
                task.wait(2)
            end
        end
    end)

    -- Stadium crowd: only in and right around the stadium --------------------------------
    task.spawn(function()
        local map = Workspace:WaitForChild("Map", 30)
        local landmarks = map and map:WaitForChild("Landmarks", 30)
        local stadium = landmarks and landmarks:WaitForChild("Stadium", 30)
        if not stadium then
            return
        end
        local boxCF, boxSize = stadium:GetBoundingBox()
        local range = Config.StadiumSoundRange or 36
        local crowd = Instance.new("Sound")
        crowd.Name = "StadiumCrowd"
        crowd.SoundId = Config.StadiumCrowd
        crowd.Looped = true
        crowd.Volume = 0
        crowd.SoundGroup = ambienceGroup
        crowd.Parent = SoundService -- not 3D: the fade below decides how loud it is
        local player = game:GetService("Players").LocalPlayer
        -- distance from the stadium's box (0 inside)
        local function distanceOut(point)
            local localPoint = boxCF:PointToObjectSpace(point)
            local half = boxSize / 2
            local dx = math.max(math.abs(localPoint.X) - half.X, 0)
            local dy = math.max(math.abs(localPoint.Y) - half.Y, 0)
            local dz = math.max(math.abs(localPoint.Z) - half.Z, 0)
            return math.sqrt(dx * dx + dy * dy + dz * dz)
        end
        local current = 0
        while true do
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            local listener = if root then root.Position else Workspace.CurrentCamera.CFrame.Position
            local out = distanceOut(listener)
            local loud = if Workspace:GetAttribute("CityEvent") == "Concert" then 1.6 else 1
            local target = if out >= range then 0 else (1 - out / range) * loud
            current += (target - current) * 0.35
            if current < 0.01 and target == 0 then
                current = 0
            end
            crowd.Volume = current
            if current > 0 and enabled() and not crowd.IsPlaying then
                crowd:Play()
            elseif (current == 0 or not enabled()) and crowd.IsPlaying then
                crowd:Stop()
            end
            task.wait(0.15)
        end
    end)

    Remotes.get("LevelUp").OnClientEvent:Connect(function()
        Sfx.play("LevelUp")
    end)
end

return AudioController
