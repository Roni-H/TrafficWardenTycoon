--!nonstrict
--[[
    LiveConfigService - reads Creator Hub > Configs (ConfigService) into the Config tables.

    The knob list, ranges and fallbacks are in Shared/LiveConfig. This service:
      * loads the global snapshot once at start (waits at most LOAD_WAIT seconds, so a slow or
        failing ConfigService never holds the server up; then the GameSettings defaults stay),
      * follows UpdateAvailable -> Refresh() so a publish in Creator Hub reaches running
        servers (Roblox says within ~5 minutes),
      * copies the validated Client knobs onto ReplicatedStorage.LiveConfig attributes.

    Uses GetConfigAsync (global values, no experiment enrolment): every player on a server
    shares one economy, so per-player A/B values would be unfair here.

    Studio: ConfigService:SetTestingValue("TicketMoney", 2) in the server command bar tests a
    value without touching Creator Hub (fires UpdateAvailable like a real publish).
]]

local ConfigService = game:GetService("ConfigService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LiveConfig = require(ReplicatedStorage.Shared.LiveConfig)

local StatService = require(script.Parent.StatService)

local LiveConfigService = {}

local LOAD_WAIT = 5

local snapshot = nil
local folder = nil
local current = {} -- [key] = value in use (live or default)

local function readValue(key)
    if not snapshot then
        return nil
    end
    local ok, value = pcall(snapshot.GetValue, snapshot, key)
    if not ok or value == nil then
        return nil
    end
    local clean = LiveConfig.validate(key, value)
    if clean == nil then
        warn(("[LiveConfig] %s = %s is not allowed (type or range): using %s"):format(key, tostring(value), tostring(LiveConfig.default(key))))
    end
    return clean
end

-- Reads every knob and applies the changed ones. Returns true when something changed.
local function applyAll(): boolean
    local changed = {}
    for _, knob in LiveConfig.Knobs do
        local value = LiveConfig.apply(knob.Key, readValue(knob.Key))
        if current[knob.Key] ~= value then
            if current[knob.Key] ~= nil then
                table.insert(changed, ("%s=%s"):format(knob.Key, tostring(value)))
            end
            current[knob.Key] = value
        end
        if knob.Client and folder and folder:GetAttribute(knob.Key) ~= value then
            folder:SetAttribute(knob.Key, value)
        end
    end
    if #changed > 0 then
        print("[LiveConfig] updated: " .. table.concat(changed, ", "))
    end
    return #changed > 0
end

-- The value of a knob right now (for debugging / admin tools).
function LiveConfigService.value(key: string)
    return current[key]
end

function LiveConfigService.start()
    folder = Instance.new("Folder")
    folder.Name = LiveConfig.FOLDER_NAME
    folder.Parent = ReplicatedStorage

    applyAll() -- defaults first, so everything has a value even before the load

    local done = false
    task.spawn(function()
        local ok, result = pcall(ConfigService.GetConfigAsync, ConfigService)
        if not ok or not result then
            warn("[LiveConfig] ConfigService did not load, GameSettings defaults are used: " .. tostring(result))
            done = true
            return
        end
        snapshot = result
        applyAll()
        done = true
        snapshot.UpdateAvailable:Connect(function()
            local refreshed = pcall(snapshot.Refresh, snapshot)
            if refreshed and applyAll() then
                -- stats shown on the HUD / in the shop are pushed again with the new bases
                for _, player in Players:GetPlayers() do
                    StatService.refresh(player)
                end
            end
        end)
    end)
    local started = os.clock()
    while not done and os.clock() - started < LOAD_WAIT do
        task.wait(0.1)
    end
end

return LiveConfigService
