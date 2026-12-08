--!nonstrict
--[[
    SecretService - uncle's secrets at the own office: the safe, the buried chest and the
    vault upstairs (Shared/Secrets, Config.Secrets). The only place that changes
    data.Secrets.

    Remote: OpenSecret(id) -> { ok, reason?, digs?, need?, opened? }
      The client asks when the player holds E at the object. Checked here: a known id, the
      status (Shared/Secrets: the one before it is open, the level, the 2nd storey for the
      vault), the player's own office (not a party owner's) and the distance to the object.
      The chest takes Config.Secrets.List Dig.Digs holds: each one answers { ok, digs, need }
      until the last, which opens it. Opening pays Money, a boost and grants the item.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local PlotLayout = require(Shared.PlotLayout)
local Remotes = require(Shared.Remotes)
local Secrets = require(Shared.Secrets)

local DataService = require(script.Parent.DataService)
local MovementGuard = require(script.Parent.MovementGuard)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local GearService = require(script.Parent.GearService)

local SecretService = {}

local digs = {} -- [player] = holds so far on the chest (this session only: digging is quick)
local lastCall = {} -- [player] = os.clock() of the last request

local function open(player, data, definition)
    data.Secrets = data.Secrets or {}
    data.Secrets[definition.Id] = true
    EconomyService.addMoney(player, definition.Money or 0)
    if definition.Boost then
        EconomyService.addBoost(player, definition.Boost.Multiplier, definition.Boost.Minutes)
    end
    if definition.Gear and not data.Owned[definition.Gear] then
        GearService.grant(player, definition.Gear)
    end
    GameEvents.fire("SecretsChanged", player)
    if Config.Secrets.Announce then
        -- the others hear about it: "Roni found uncle's buried treasure!" (makes them curious)
        local message = Locale.token("secret.announce." .. definition.Id, { name = player.DisplayName })
        for _, other in Players:GetPlayers() do
            if other ~= player then
                Remotes.get("Notify"):FireClient(other, message)
            end
        end
    end
end

local function request(player, id)
    if type(id) ~= "string" or not Secrets.BY_ID[id] then
        return { ok = false }
    end
    local now = os.clock()
    if lastCall[player] and now - lastCall[player] < Config.Secrets.DigCooldown then
        return { ok = false }
    end
    lastCall[player] = now
    local data = DataService.get(player)
    local plot = PlotLayout.plotOf(player)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not data or not plot or not root or PlotLayout.hqPlotOf(player) ~= plot then
        return { ok = false }
    end
    local level = data.Level or 1
    local status = Secrets.status(id, level, data.Secrets)
    local definition = Secrets.BY_ID[id]
    if status == "Locked" then
        return { ok = false, reason = Locale.token("secret.locked", { level = definition.Level }) }
    elseif status == "NeedsKey" then
        return { ok = false, reason = Locale.token("secret.needs_key") }
    elseif status ~= "Ready" then
        return { ok = false }
    end
    local offset = root.Position - PlotLayout.point(plot, Secrets.point(id, level))
    local far = if id == "Vault" then offset.Magnitude else Vector2.new(offset.X, offset.Z).Magnitude
    if far > Config.Secrets.Distance or not MovementGuard.trusted(player) then
        return { ok = false, reason = Locale.token("secret.too_far") }
    end
    if definition.Digs then
        digs[player] = (digs[player] or 0) + 1
        if digs[player] < definition.Digs then
            return { ok = true, digs = digs[player], need = definition.Digs }
        end
        digs[player] = nil
    end
    open(player, data, definition)
    return { ok = true, opened = true }
end

function SecretService.start()
    Remotes.getFunction("OpenSecret").OnServerInvoke = request
    Players.PlayerRemoving:Connect(function(player)
        digs[player] = nil
        lastCall[player] = nil
    end)
end

return SecretService
