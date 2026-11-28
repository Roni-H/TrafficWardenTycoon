--!nonstrict
--[[
    PartyCrossServer - lets PartyService invite a friend who is on ANOTHER server of this game.

    The game runs many small servers (one plot per player, PlotLayout.Count players each), so
    friends often land apart. PartyService keeps its normal same-server path and only calls
    this module when the invited userId is not on this server:

      1. sendInvite: the inviter's server publishes { ToUserId, FromUserId, FromName,
         CompanyName, FromJobId, Role, Expires } on MessagingService topic
         Config.Party.CrossServer.Topic and remembers the invite as "outgoing".
      2. Every server subscribes to that topic. The server that has ToUserId shows the
         normal invite popup (PartyService gets the record through callbacks.received).
      3. On accept, teleportTo sends the player to FromJobId with TeleportAsync +
         TeleportOptions.ServerInstanceId (TeleportToPlaceInstance is deprecated).
      4. When the player lands, the inviter's server finds its own outgoing record and hands
         them to PartyService (callbacks.arrived), which runs the ordinary accept().

    The arriving player is trusted only because THIS server sent them an invite: teleport
    data comes through the client and is only used as a hint for which inviter it was.

    MessagingService is best effort (no delivery guarantee, rate limited, 1 kB per message),
    so nothing here waits for an answer: an invite that never arrives just expires.
    Expires travels as unix time (os.time) because os.clock() is local to each server; the
    receiver turns it back into its own os.clock() deadline.

    Studio: MessagingService needs "Enable Studio Access to API Services", and a Studio
    playtest is a single server, so a cross-server invite can't be seen there. Teleports
    don't work in Studio either (accept shows party.cross.teleport_failed). Real testing
    needs two live servers of the published game.
]]

local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local PlotLayout = require(Shared.PlotLayout)

local DataService = require(script.Parent.DataService)

local K = Locale.token
local P = Config.Party
local CS = P.CrossServer

local MAX_COMPANY_NAME = 60 -- keeps a message far below the 1 kB limit

local PartyCrossServer = {}

local callbacks = nil -- { received = fn(target, record), arrived = fn(player, owner, role), notify = fn(player, token) }
local subscription = nil
local outgoing = {} -- [targetUserId] = { [ownerUserId] = { Role = role, Expires = os.clock() deadline } }
local lastSent = {} -- [player] = os.clock()
local publishTimes = {} -- os.clock() of this server's recent publishes (budget window)
local teleporting = {} -- [player] = inviter's name, while a cross-server teleport is in flight

local function serverCapacity()
    -- Every player needs one of the shared plots, whatever Max Players says.
    return math.min(Players.MaxPlayers, PlotLayout.Count)
end

local function budgetLeft(now)
    local kept = {}
    for _, at in publishTimes do
        if now - at < 60 then
            table.insert(kept, at)
        end
    end
    publishTimes = kept
    return #publishTimes < CS.PublishPerMinute
end

local function pruneOutgoing(now)
    for targetId, list in outgoing do
        for ownerId, entry in list do
            if entry.Expires < now then
                list[ownerId] = nil
            end
        end
        if not next(list) then
            outgoing[targetId] = nil
        end
    end
end

local function displayNameOf(userId)
    local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
    return if ok and type(name) == "string" then name else tostring(userId)
end

-- Inviter's server. `player` already passed PartyService's own checks (not a member, room
-- in the team). Returns ok, reasonToken.
function PartyCrossServer.sendInvite(player, targetUserId, role, companyName)
    local now = os.clock()
    if lastSent[player] and now - lastSent[player] < CS.PlayerCooldown then
        return false, K("reason.wait")
    end
    if not budgetLeft(now) then
        return false, K("reason.wait")
    end
    -- The friend could never get in: don't send a teleport they can't use.
    if #Players:GetPlayers() >= serverCapacity() then
        return false, K("party.cross.your_server_full")
    end
    -- Only friends: stops anyone from spamming random userIds across every server.
    local okFriend, isFriend = pcall(player.IsFriendsWithAsync, player, targetUserId)
    if not okFriend or not isFriend then
        return false, K("party.reason.no_player")
    end
    if not player.Parent then
        return false, K("reason.invalid")
    end

    lastSent[player] = now
    table.insert(publishTimes, now)
    pruneOutgoing(now)
    outgoing[targetUserId] = outgoing[targetUserId] or {}
    outgoing[targetUserId][player.UserId] = { Role = role, Expires = now + P.InviteSeconds + CS.ArrivalGraceSeconds }

    local message = {
        ToUserId = targetUserId,
        FromUserId = player.UserId,
        FromName = player.DisplayName,
        CompanyName = string.sub(companyName or "", 1, MAX_COMPANY_NAME),
        FromJobId = game.JobId,
        Role = role,
        Expires = os.time() + P.InviteSeconds,
    }
    local ok, err = pcall(MessagingService.PublishAsync, MessagingService, CS.Topic, message)
    if not ok then
        warn("[PartyCrossServer] publish failed: " .. tostring(err))
        if outgoing[targetUserId] then
            outgoing[targetUserId][player.UserId] = nil
        end
        return false, K("party.cross.send_failed")
    end
    return true, K("party.cross.invite_sent", { name = displayNameOf(targetUserId) })
end

-- Invited player's server, after PartyService checked the invite is still valid.
-- Returns ok, reasonToken. A teleport that fails later reports through TeleportInitFailed.
function PartyCrossServer.teleportTo(player, record)
    if teleporting[player] then
        return false, K("reason.wait")
    end
    local options = Instance.new("TeleportOptions")
    options.ServerInstanceId = record.JobId
    options:SetTeleportData({ PartyInviteFrom = record.FromUserId })
    teleporting[player] = record.FromName
    local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player }, options)
    options:Destroy()
    if not ok then
        teleporting[player] = nil
        warn("[PartyCrossServer] teleport failed for " .. player.Name .. ": " .. tostring(err))
        return false, K("party.cross.teleport_failed")
    end
    return true, K("party.cross.travelling", { name = record.FromName })
end

-- Message from another server -------------------------------------------------------------

local function onMessage(message)
    local data = type(message) == "table" and message.Data
    if type(data) ~= "table" then
        return
    end
    if type(data.ToUserId) ~= "number" or type(data.FromUserId) ~= "number" or type(data.FromJobId) ~= "string" then
        return
    end
    if data.FromJobId == game.JobId or data.FromJobId == "" then
        return -- our own publish (same-server invites never come this way)
    end
    local target = Players:GetPlayerByUserId(data.ToUserId)
    if not target then
        return -- not on this server: nearly every server ignores nearly every message
    end
    local remaining = (if type(data.Expires) == "number" then data.Expires else 0) - os.time()
    remaining = math.min(remaining, P.InviteSeconds) -- clocks between servers can disagree
    if remaining <= 0 then
        return
    end
    callbacks.received(target, {
        Remote = true,
        FromUserId = data.FromUserId,
        FromName = if type(data.FromName) == "string" then data.FromName else "?",
        CompanyName = if type(data.CompanyName) == "string" then string.sub(data.CompanyName, 1, MAX_COMPANY_NAME) else "",
        Role = if data.Role == "CoOwner" then "CoOwner" else "Worker",
        JobId = data.FromJobId,
        Expires = os.clock() + remaining,
        Seconds = remaining,
    })
end

local function subscribe()
    for attempt = 1, 3 do
        local ok, result = pcall(MessagingService.SubscribeAsync, MessagingService, CS.Topic, function(message)
            local okHandle, err = pcall(onMessage, message)
            if not okHandle then
                warn("[PartyCrossServer] bad message: " .. tostring(err))
            end
        end)
        if ok then
            subscription = result
            return
        end
        warn(("[PartyCrossServer] subscribe failed (attempt %d): %s"):format(attempt, tostring(result)))
        task.wait(attempt * 5)
    end
    warn("[PartyCrossServer] cross-server invites can't be RECEIVED on this server (MessagingService unavailable)")
end

-- Arrival on the inviter's server -----------------------------------------------------------

local function onPlayerAdded(player)
    local list = outgoing[player.UserId]
    if not list then
        return
    end
    local now = os.clock()
    local joinData = player:GetJoinData()
    local hint = type(joinData) == "table" and type(joinData.TeleportData) == "table" and joinData.TeleportData.PartyInviteFrom
    local ownerId, entry = nil, nil
    if type(hint) == "number" and list[hint] and list[hint].Expires > now then
        ownerId, entry = hint, list[hint]
    else
        for id, candidate in list do
            if candidate.Expires > now and Players:GetPlayerByUserId(id) then
                ownerId, entry = id, candidate
                break
            end
        end
    end
    if not ownerId then
        return
    end
    list[ownerId] = nil
    if not next(list) then
        outgoing[player.UserId] = nil
    end

    task.spawn(function()
        -- PartyService needs the player's data (company, state); wait for Main to load it.
        local deadline = os.clock() + CS.ArrivalDataWait
        while player.Parent and not DataService.get(player) and os.clock() < deadline do
            task.wait(0.5)
        end
        local owner = Players:GetPlayerByUserId(ownerId)
        if not player.Parent or not DataService.get(player) then
            return
        end
        if not owner then
            callbacks.notify(player, K("party.reason.expired"))
            return
        end
        callbacks.arrived(player, owner, entry.Role)
    end)
end

function PartyCrossServer.start(hooks)
    callbacks = hooks
    task.spawn(subscribe)
    game:BindToClose(function()
        if subscription then
            subscription:Disconnect()
            subscription = nil
        end
    end)

    Players.PlayerAdded:Connect(onPlayerAdded)
    Players.PlayerRemoving:Connect(function(player)
        lastSent[player] = nil
        teleporting[player] = nil
        -- Their outgoing invites can't be accepted any more.
        for targetId, list in outgoing do
            list[player.UserId] = nil
            if not next(list) then
                outgoing[targetId] = nil
            end
        end
    end)

    -- Fires when a teleport could not start and the player is still here.
    TeleportService.TeleportInitFailed:Connect(function(player, result, errorMessage)
        local name = teleporting[player]
        if not name or not player:IsA("Player") then
            return
        end
        teleporting[player] = nil
        warn(("[PartyCrossServer] teleport of %s failed: %s %s"):format(player.Name, tostring(result), tostring(errorMessage)))
        local token
        if result == Enum.TeleportResult.GameFull then
            token = K("party.cross.server_full", { name = name })
        elseif result == Enum.TeleportResult.GameEnded or result == Enum.TeleportResult.GameNotFound then
            token = K("party.cross.server_gone")
        else
            token = K("party.cross.teleport_failed")
        end
        callbacks.notify(player, token)
    end)
end

return PartyCrossServer
