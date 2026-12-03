--!nonstrict
--[[
    Graphics - the player's graphics choice (Settings "Graphics": 1 Auto, 2 Performance,
    3 Quality) as one answer: light() = run the light version (no shadows or glow, fewer
    traffic cars). Auto picks it on a phone (touch, no keyboard) or when Roblox's own
    graphics slider is low (1-4 of 10). Changed fires when the answer may have moved.

        Graphics.light()  -> boolean
        Graphics.mode()   -> 1 | 2 | 3
        Graphics.Changed:Connect(fn)
]]

local UserInputService = game:GetService("UserInputService")

local Settings = require(script.Parent:WaitForChild("Settings"))

local Graphics = {}

local AUTO, PERFORMANCE, QUALITY = 1, 2, 3
local LOW_QUALITY = 4 -- Roblox quality levels 1..LOW_QUALITY count as low

local changed = Instance.new("BindableEvent")
Graphics.Changed = changed.Event

local function robloxLevel()
    local ok, level = pcall(function()
        local saved = UserSettings():GetService("UserGameSettings").SavedQualityLevel
        if saved == Enum.SavedQualitySetting.Automatic then
            return nil
        end
        return saved.Value
    end)
    return if ok then level else nil
end

function Graphics.mode()
    return Settings.get("Graphics") or AUTO
end

function Graphics.light()
    local mode = Graphics.mode()
    if mode == PERFORMANCE then
        return true
    elseif mode == QUALITY then
        return false
    end
    if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
        return true
    end
    local level = robloxLevel()
    return level ~= nil and level <= LOW_QUALITY
end

Settings.Changed:Connect(function(key)
    if key == "Graphics" then
        changed:Fire()
    end
end)
pcall(function()
    UserSettings():GetService("UserGameSettings"):GetPropertyChangedSignal("SavedQualityLevel"):Connect(function()
        changed:Fire()
    end)
end)

return Graphics
