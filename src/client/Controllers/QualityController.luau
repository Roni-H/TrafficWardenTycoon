--!nonstrict
--[[
    QualityController - lighter post effects where the frame rate matters most.

    When Util/Graphics says "light" (the Settings window's Graphics choice: Performance, or
    Auto on a phone / with Roblox's graphics quality set low), the costly full-screen effects
    in Lighting are switched off on this client only: SunRays, Bloom and DepthOfField.
    ColorCorrection and Atmosphere stay - they are cheap and set the city's look. Global
    shadows go too: with ~30 000 shadow-casting parts in the city they are one of the biggest
    costs on a weak GPU. A change of the setting or of Roblox's slider re-checks at once.
]]

local Lighting = game:GetService("Lighting")

local Graphics = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Graphics"))

local QualityController = {}

local HEAVY = { SunRaysEffect = true, BloomEffect = true, DepthOfFieldEffect = true }

local original = {} -- [effect] = Enabled as the map set it
local originalShadows = nil -- Lighting.GlobalShadows as the map set it

local function apply()
    local light = Graphics.light()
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
    Graphics.Changed:Connect(apply)
end

return QualityController
