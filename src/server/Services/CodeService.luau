--!nonstrict
--[[
    CodeService - redeem codes (Store > Codes) and the admin tool that makes them (/codes).

    A code is one record in its own DataStore (Config.Codes.StoreName), key "code_<CODE>":
        { Code, Rewards = { Money?, Cash?, Item?, BoostKind?, BoostMinutes?, Legendary? },
          MaxUses (0 = unlimited), Uses, ExpiresAt (os.time, 0 = never), Disabled,
          CreatedBy, CreatedAt }
    Key "index" lists every code for the admin tool. Uses are counted with UpdateAsync, so
    servers never hand out more than MaxUses. Each player can redeem a code once
    (data.RedeemedCodes, saved with the session lock).

    Rewards are given by MonetizationService.grantRewards: Money = flat $, Cash = minutes of
    income (grows with the level), Item = any Gear id (pets, auras, nametags, cars ...),
    BoostKind + BoostMinutes = a 2x boost, Legendary = Legendary cars.

    Codes are not player data, so they live outside DataService (like the leaderboard's
    OrderedDataStore) and Studio uses the same store: a code made in Studio works live.
    Without DataStore access (Studio API access off) codes live in memory for testing.

    RedeemCode(code) -> { ok, reason }
    AdminCodes(action, args) -> { ok, reason?, codes? }, admins only (AdminService.isAdmin):
        "list" | "create" (spec) | "toggle" (code) | "delete" (code)
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Gear = require(Shared.Gear)
local Locale = require(Shared.Locale)
local Monetization = require(Shared.Monetization)
local Remotes = require(Shared.Remotes)

local AdminService = require(script.Parent.AdminService)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local MonetizationService = require(script.Parent.MonetizationService)

local C = Config.Codes
local K = Locale.token
local INDEX_KEY = "index"

local CodeService = {}

local store = nil -- DataStore, or nil when the memory fallback is in use
local memory = {} -- [key] = value (fallback)
local lastTry = {} -- [player] = os.clock() of the last redeem
local lastAdmin = {} -- [player] = os.clock() of the last admin change
local fails = {} -- [player] = { os.clock() of recent failed tries }

do
    local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, C.StoreName)
    if ok then
        store = result
    end
end

-- UpdateAsync on the store (or memory). fn(old) -> new | nil (nil = don't write).
local function update(key, fn)
    if store then
        local ok, result = pcall(function()
            return store:UpdateAsync(key, fn)
        end)
        if ok then
            return true, result
        end
        -- Studio without API access: switch to memory for the rest of the session
        if game:GetService("RunService"):IsStudio() and string.find(tostring(result), "API", 1, true) then
            warn("[CodeService] DataStore API access is off in Studio: codes are kept in memory only")
            store = nil
        else
            warn("[CodeService] " .. tostring(result))
            return false, nil
        end
    end
    local new = fn(memory[key])
    if new ~= nil then
        memory[key] = new
    end
    return true, new or memory[key]
end

local function read(key)
    if store then
        local ok, result = pcall(function()
            return store:GetAsync(key)
        end)
        if ok then
            return true, result
        end
        if game:GetService("RunService"):IsStudio() and string.find(tostring(result), "API", 1, true) then
            store = nil
        else
            return false, nil
        end
    end
    return true, memory[key]
end

local function remove(key)
    if store then
        local ok = pcall(function()
            store:RemoveAsync(key)
        end)
        return ok
    end
    memory[key] = nil
    return true
end

-- "  summer-26 " -> "SUMMER-26", nil when it can't be a code
function CodeService.normalize(text)
    if type(text) ~= "string" or #text > 64 then
        return nil
    end
    local code = string.upper((string.gsub(text, "%s", "")))
    if #code < C.MinLength or #code > C.MaxLength or string.find(code, "[^A-Z0-9_%-]") then
        return nil
    end
    return code
end

local function codeKey(code)
    return "code_" .. code
end

local function whole(value, min, max)
    if type(value) ~= "number" or value ~= value then
        return nil
    end
    value = math.floor(value)
    if value < min or value > max then
        return nil
    end
    return value
end

-- What the rewards give, as a bundle for MonetizationService.grantRewards.
local function bundleOf(rewards)
    local bundle = {}
    if (rewards.Money or 0) > 0 then
        bundle.Money = rewards.Money
    end
    if (rewards.Cash or 0) > 0 then
        bundle.Cash = rewards.Cash
    end
    if rewards.Item and Gear.byId[rewards.Item] then
        bundle.Items = { rewards.Item }
    end
    if rewards.BoostKind and (rewards.BoostMinutes or 0) > 0 then
        bundle.Boosts = { { Kind = rewards.BoostKind, Multiplier = 2, Minutes = rewards.BoostMinutes } }
    end
    if (rewards.Legendary or 0) > 0 then
        bundle.Legendary = rewards.Legendary
    end
    return bundle
end

-- The admin tool's form -> a clean record, or nil + reason. Never trusts the client.
local function validate(spec)
    if type(spec) ~= "table" then
        return nil, K("reason.invalid")
    end
    local code = CodeService.normalize(spec.Code)
    if not code then
        return nil, K("admin.codes.bad_code", { min = C.MinLength, max = C.MaxLength })
    end
    local rewards = {}
    rewards.Money = whole(spec.Money or 0, 0, C.MaxMoney)
    rewards.Cash = whole(spec.Cash or 0, 0, C.MaxMinutes)
    rewards.Legendary = whole(spec.Legendary or 0, 0, C.MaxLegendary)
    if not rewards.Money or not rewards.Cash or not rewards.Legendary then
        return nil, K("admin.codes.bad_number")
    end
    if spec.Item ~= nil and spec.Item ~= "" then
        local item = type(spec.Item) == "string" and Gear.byId[spec.Item]
        if not item or item.None or item.Stock then
            return nil, K("admin.codes.bad_item")
        end
        rewards.Item = spec.Item
    end
    if spec.BoostKind ~= nil and spec.BoostKind ~= "" then
        if not table.find(Monetization.BoostKinds, spec.BoostKind) then
            return nil, K("admin.codes.bad_boost")
        end
        local minutes = whole(spec.BoostMinutes or 0, 1, C.MaxMinutes)
        if not minutes then
            return nil, K("admin.codes.bad_boost")
        end
        rewards.BoostKind, rewards.BoostMinutes = spec.BoostKind, minutes
    end
    if next(bundleOf(rewards)) == nil then
        return nil, K("admin.codes.no_reward")
    end
    local maxUses = whole(spec.MaxUses or 0, 0, C.MaxUses)
    local hours = whole(spec.Hours or 0, 0, C.MaxHours)
    if not maxUses or not hours then
        return nil, K("admin.codes.bad_number")
    end
    return {
        Code = code,
        Rewards = rewards,
        MaxUses = maxUses,
        Uses = 0,
        ExpiresAt = if hours > 0 then os.time() + hours * 3600 else 0,
        Disabled = false,
        CreatedAt = os.time(),
    }
end

local function codeNames()
    local ok, index = read(INDEX_KEY)
    if not ok then
        return nil
    end
    local names = {}
    for code in (type(index) == "table" and index or {}) do
        table.insert(names, code)
    end
    return names
end

local function listCodes()
    local names = codeNames()
    if not names then
        return nil
    end
    local codes = {}
    for _, code in names do
        local ok, record = read(codeKey(code))
        if ok and type(record) == "table" then
            table.insert(codes, record)
        end
    end
    table.sort(codes, function(a, b)
        return (a.CreatedAt or 0) > (b.CreatedAt or 0)
    end)
    return codes
end

-- Admin tool -------------------------------------------------------------------------------

local ADMIN = {}

function ADMIN.list()
    local codes = listCodes()
    if not codes then
        return { ok = false, reason = K("code.error") }
    end
    return { ok = true, codes = codes, Now = os.time() }
end

function ADMIN.create(player, spec)
    local record, reason = validate(spec)
    if not record then
        return { ok = false, reason = reason }
    end
    record.CreatedBy = player.Name
    local exists = false
    local ok = update(codeKey(record.Code), function(old)
        if old ~= nil then
            exists = true
            return nil
        end
        return record
    end)
    if not ok then
        return { ok = false, reason = K("code.error") }
    end
    if exists then
        return { ok = false, reason = K("admin.codes.exists", { code = record.Code }) }
    end
    update(INDEX_KEY, function(index)
        index = if type(index) == "table" then index else {}
        index[record.Code] = true
        return index
    end)
    print(string.format("[CodeService] %s created code %s", player.Name, record.Code))
    local result = ADMIN.list()
    result.reason = K("admin.codes.created", { code = record.Code })
    return result
end

function ADMIN.toggle(player, args)
    local code = CodeService.normalize(type(args) == "table" and args.Code)
    if not code then
        return { ok = false, reason = K("reason.invalid") }
    end
    local ok = update(codeKey(code), function(old)
        if type(old) ~= "table" then
            return nil
        end
        old.Disabled = not old.Disabled
        return old
    end)
    if not ok then
        return { ok = false, reason = K("code.error") }
    end
    print(string.format("[CodeService] %s toggled code %s", player.Name, code))
    return ADMIN.list()
end

function ADMIN.delete(player, args)
    local code = CodeService.normalize(type(args) == "table" and args.Code)
    if not code then
        return { ok = false, reason = K("reason.invalid") }
    end
    if not remove(codeKey(code)) then
        return { ok = false, reason = K("code.error") }
    end
    update(INDEX_KEY, function(index)
        if type(index) ~= "table" then
            return nil
        end
        index[code] = nil
        return index
    end)
    print(string.format("[CodeService] %s deleted code %s", player.Name, code))
    local result = ADMIN.list()
    result.reason = K("admin.codes.deleted", { code = code })
    return result
end

-- Redeeming --------------------------------------------------------------------------------

local function tooManyFails(player)
    local now = os.clock()
    local recent = {}
    for _, at in fails[player] or {} do
        if now - at < 60 then
            table.insert(recent, at)
        end
    end
    fails[player] = recent
    return #recent >= C.MaxFailsPerMinute
end

local function fail(player, reason)
    fails[player] = fails[player] or {}
    table.insert(fails[player], os.clock())
    return { ok = false, reason = reason }
end

function CodeService.redeem(player, text)
    local data = DataService.get(player)
    if not data then
        return { ok = false, reason = K("reason.invalid") }
    end
    local now = os.clock()
    if (lastTry[player] and now - lastTry[player] < C.RedeemCooldown) or tooManyFails(player) then
        return { ok = false, reason = K("code.wait") }
    end
    lastTry[player] = now
    local code = CodeService.normalize(text)
    if not code then
        return fail(player, K("code.not_found"))
    end
    data.RedeemedCodes = data.RedeemedCodes or {}
    if data.RedeemedCodes[code] then
        return fail(player, K("code.already"))
    end
    -- count the use first; a code that is used up never gives more
    local reason = nil
    local ok, record = update(codeKey(code), function(old)
        if type(old) ~= "table" then
            reason = K("code.not_found")
        elseif old.Disabled then
            reason = K("code.not_found")
        elseif (old.ExpiresAt or 0) > 0 and os.time() >= old.ExpiresAt then
            reason = K("code.expired")
        elseif (old.MaxUses or 0) > 0 and (old.Uses or 0) >= old.MaxUses then
            reason = K("code.used_up")
        else
            reason = nil
            old.Uses = (old.Uses or 0) + 1
            return old
        end
        return nil
    end)
    if not ok then
        return { ok = false, reason = K("code.error") }
    end
    if reason or type(record) ~= "table" then
        return fail(player, reason or K("code.not_found"))
    end
    if not player.Parent or not DataService.get(player) then
        return { ok = false, reason = K("code.error") }
    end
    data.RedeemedCodes[code] = os.time()
    MonetizationService.grantRewards(player, bundleOf(record.Rewards), "code.redeemed")
    GameEvents.fire("CodeRedeemed", player, code)
    print(string.format("[CodeService] %s redeemed %s (%d/%s)", player.Name, code, record.Uses, if (record.MaxUses or 0) > 0 then tostring(record.MaxUses) else "inf"))
    return { ok = true, reason = K("code.done", { code = code }) }
end

function CodeService.start()
    Remotes.getFunction("RedeemCode").OnServerInvoke = function(player, text)
        local ok, result = pcall(CodeService.redeem, player, text)
        if not ok then
            warn("[CodeService] " .. tostring(result))
            return { ok = false, reason = K("code.error") }
        end
        return result
    end
    Remotes.getFunction("AdminCodes").OnServerInvoke = function(player, action, args)
        if not AdminService.isAdmin(player) then
            return { ok = false, reason = K("reason.invalid") }
        end
        local handler = type(action) == "string" and ADMIN[action]
        if not handler then
            return { ok = false, reason = K("reason.invalid") }
        end
        local now = os.clock()
        if action ~= "list" then
            if lastAdmin[player] and now - lastAdmin[player] < 0.4 then
                return { ok = false, reason = K("code.wait") }
            end
            lastAdmin[player] = now
        end
        local ok, result = pcall(handler, player, args)
        if not ok then
            warn("[CodeService] " .. tostring(result))
            return { ok = false, reason = K("code.error") }
        end
        return result
    end
    Players.PlayerRemoving:Connect(function(player)
        lastTry[player] = nil
        lastAdmin[player] = nil
        fails[player] = nil
    end)
end

return CodeService
