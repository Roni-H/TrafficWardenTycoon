--!nonstrict
--[[
    LocaleController - keeps Locale in the language of the player's Language setting and
    translates texts that don't come from client scripts: tagged ProximityPrompts (created by
    the server) and tagged TextLabels in the map.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))

local Settings = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Settings"))

local LocaleController = {}

local function localizePrompt(prompt)
    if not prompt:IsA("ProximityPrompt") then
        return
    end
    local actionKey, objectKey = prompt:GetAttribute("ActionKey"), prompt:GetAttribute("ObjectKey")
    if actionKey then
        Locale.bind(prompt, "ActionText", Locale.token(actionKey))
    end
    if objectKey then
        Locale.bind(prompt, "ObjectText", Locale.token(objectKey))
    end
end

local function localizeText(label)
    local key = label:GetAttribute("LocaleKey")
    if key and (label:IsA("TextLabel") or label:IsA("TextButton")) then
        Locale.bind(label, "Text", Locale.token(key))
    end
end

local function watch(tag, callback)
    CollectionService:GetInstanceAddedSignal(tag):Connect(callback)
    for _, instance in CollectionService:GetTagged(tag) do
        callback(instance)
    end
end

function LocaleController.start()
    Locale.setLanguage(Settings.get("Language"))
    Settings.Changed:Connect(function(key, value)
        if key == "Language" then
            Locale.setLanguage(value)
        end
    end)
    watch(Locale.PROMPT_TAG, localizePrompt)
    watch(Locale.TEXT_TAG, localizeText)
end

return LocaleController
