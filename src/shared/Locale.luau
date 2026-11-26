--!nonstrict
--[[
    Locale - every text the player sees. Texts live in Shared/locales/<xx>_locale, one flat
    table per language with the same keys. English is the default and the fallback.

        Locale.get("hud.tickets", { n = 5 })     -> "Tickets: 5" in the current language
        Locale.token("hud.tickets", { n = 5 })   -> a token: the key and its arguments
        Locale.format("{a} - {b}", { a = token, b = "x" })  -> a token without its own key
        Locale.resolve(token or string)          -> string

    Tokens are plain tables, so the server sends and saves them and every client reads them
    in its own language. Never send or save a translated string.

        Locale.bind(label, "Text", token)        -- set now and again when the language changes
        Locale.Changed:Connect(function() ... end)  -- redraw texts made with Locale.get

    Ui.new / Ui.text / Ui.button ... bind tokens automatically. The server always runs in
    English; the client's language follows the Language setting (LocaleController).

    To add a language: add locales/xx_locale and a line at the END of Languages (the saved
    setting is the index), and raise PlayerSettings.Language.Options in Config.
]]

local CollectionService = game:GetService("CollectionService")

local folder = script.Parent:WaitForChild("locales")

local Locale = {}

Locale.Languages = {
    { Id = "en", Name = "English" },
    { Id = "br", Name = "Português (Brasil)" },
    { Id = "ru", Name = "Русский" },
    { Id = "id", Name = "Bahasa Indonesia" },
    { Id = "de", Name = "Deutsch" },
    { Id = "ph", Name = "Filipino" },
    { Id = "fr", Name = "Français" },
    { Id = "fi", Name = "Suomi" },
}
Locale.PROMPT_TAG = "LocalizedPrompt"
Locale.TEXT_TAG = "LocalizedText" -- TextLabels in the map: attribute LocaleKey

local changedEvent = Instance.new("BindableEvent")
Locale.Changed = changedEvent.Event

local tables = {} -- [languageId] = { [key] = text }, loaded when first needed
local current = 1
local bindings = {} -- [instance] = { [property] = token, __connection }
local warned = {}

local function textsOf(id: string)
    local texts = tables[id]
    if not texts then
        texts = table.clone(require(folder:WaitForChild(id .. "_locale")))
        -- Text packs locales/<id>_locale_<name> are merged on top, so a feature can keep its
        -- texts in its own module (e.g. en_locale_upgrades).
        local prefix = id .. "_locale_"
        for _, pack in folder:GetChildren() do
            if pack:IsA("ModuleScript") and string.sub(pack.Name, 1, #prefix) == prefix then
                for key, text in require(pack) do
                    texts[key] = text
                end
            end
        end
        tables[id] = texts
    end
    return texts
end

local function rawText(key: string): string?
    return textsOf(Locale.Languages[current].Id)[key] or textsOf("en")[key]
end

local function fill(text: string, args): string
    if not args then
        return text
    end
    return (string.gsub(text, "{(%w+)}", function(name)
        local value = args[name]
        return if value == nil then nil else Locale.resolve(value)
    end))
end

function Locale.has(key: string): boolean
    return rawText(key) ~= nil
end

function Locale.get(key: string, args): string
    local text = rawText(key)
    if not text then
        if not warned[key] then
            warned[key] = true
            warn("[Locale] missing text " .. key)
        end
        return key
    end
    return fill(text, args)
end

function Locale.token(key: string, args)
    return { Key = key, Args = args }
end

function Locale.format(template: string, args)
    return { Template = template, Args = args }
end

function Locale.isToken(value): boolean
    return type(value) == "table" and (type(value.Key) == "string" or type(value.Template) == "string")
end

function Locale.resolve(value): string
    if Locale.isToken(value) then
        return if value.Key then Locale.get(value.Key, value.Args) else fill(value.Template, value.Args)
    end
    return if value == nil then "" else tostring(value)
end

-- string.upper only knows A-Z. Latin-1 and Cyrillic covers every language above.
function Locale.upper(value): string
    return (string.gsub(string.upper(Locale.resolve(value)), utf8.charpattern, function(char)
        if #char == 1 then
            return nil
        end
        local code = utf8.codepoint(char)
        if (code >= 0xE0 and code <= 0xFE and code ~= 0xF7) or (code >= 0x430 and code <= 0x44F) then
            return utf8.char(code - 0x20)
        elseif code >= 0x450 and code <= 0x45F then
            return utf8.char(code - 0x50)
        elseif code == 0x153 then
            return utf8.char(0x152)
        end
        return nil
    end))
end

-- Set instance[property] now and whenever the language changes. Binding again replaces.
function Locale.bind(instance: Instance, property: string, value)
    local entry = bindings[instance]
    if not Locale.isToken(value) then
        if entry then
            entry.Tokens[property] = nil
        end
        instance[property] = value
        return
    end
    if not entry then
        entry = { Tokens = {} }
        bindings[instance] = entry
        instance.Destroying:Once(function()
            bindings[instance] = nil
        end)
    end
    entry.Tokens[property] = value
    instance[property] = Locale.resolve(value)
end

function Locale.language(): number
    return current
end

function Locale.setLanguage(index: number)
    if index == current or not Locale.Languages[index] then
        return
    end
    current = index
    for instance, entry in bindings do
        for property, token in entry.Tokens do
            instance[property] = Locale.resolve(token)
        end
    end
    changedEvent:Fire()
end

-- Server: a ProximityPrompt is shared by everyone, so each client translates its own copy.
function Locale.tagPrompt(prompt: ProximityPrompt, actionKey: string, objectKey: string?)
    prompt.ActionText = Locale.get(actionKey)
    prompt:SetAttribute("ActionKey", actionKey)
    if objectKey then
        prompt.ObjectText = Locale.get(objectKey)
        prompt:SetAttribute("ObjectKey", objectKey)
    end
    CollectionService:AddTag(prompt, Locale.PROMPT_TAG)
end

return Locale
