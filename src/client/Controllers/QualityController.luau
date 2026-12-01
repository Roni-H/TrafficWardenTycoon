--!nonstrict
--[[
    QualityController - lighter post effects where the frame rate matters most.

    On a phone (touch, no keyboard) or when the player has set Roblox's graphics quality low
    (1-4 of 10), the costly full-screen effects in Lighting are switched off on this client
    only: SunRays, Bloom and DepthOfField. ColorCorrection and Atmosphere stay - they are
    cheap and set the city's look. Global shadows go too: with ~30 000 shadow-casting parts
    in the city they are one of the biggest costs on a weak GPU. Changing the graphics
    slider re-checks at once.
]]

local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")

local QualityController = {}

local HEAVY = { SunRaysEffect = true, BloomEffect = true, DepthOfFieldEffect = true }
local LOW_QUALITY = 4 -- Roblox quality levels 1..LOW_QUALITY count as low

local original = {} -- [effect] = Enabled as the map set it
local originalShadows = nil -- Lighting.GlobalShadows as the map set it

local function isPhone(): boolean
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function qualityLevel(): number?
    local ok, level = pcall(function()
        local settings = UserSettings():GetService("UserGameSettings")
        local saved = settings.SavedQualityLevel
        if saved == Enum.SavedQualitySetting.Automatic then
            return nil
        end
        return saved.Value
    end)
    return if ok then level else nil
end

local function apply()
    local level = qualityLevel()
    local light = isPhone() or (level ~= nil and level <= LOW_QUALITY)
    for _, effect in Lighting:GetChildren() do
        if HEAVY[effect.ClassName] then
            if original[effect] == nil then
                original[effect] = effect.Enabled
            end
            effect.Enabled = original[effect] and not light
        end
    end
    if originalShadows == nil then
        originalShadows = Lighting.GlobalShadows
    end
    Lighting.GlobalShadows = originalShadows and not light
end

function QualityController.start()
    apply()
    Lighting.ChildAdded:Connect(function()
        task.defer(apply)
    end)
    pcall(function()
        local settings = UserSettings():GetService("UserGameSettings")
        settings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(apply)
    end)
end

return QualityController
