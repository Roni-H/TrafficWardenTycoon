--!nonstrict
--[[
    PartyService - play together in one company.

    A player (the owner) invites others on the server into their company party. A member
    has a role the owner can change at any time:

      Worker   works for the owner: of every ticket reward the owner's company gets
               (1 - Party.WorkerShare) and the worker keeps Party.WorkerShare. XP stays
               with the worker.
      CoOwner  runs the company together with the owner: all ticket money goes to the
               shared company, and the co-owner can build the office, hire staff and use
               the company computer of the owner (their own company rests meanwhile).

    Members drive and walk in the areas the owner's company has opened (the map opens per
    HQ, by the HQ's level). Player attributes for the client: PartyOwner (UserId),
    PartyRole ("Owner" | "Worker" | "CoOwner"), HQPlot (the owner's plot, co-owners only).

    PartyAction(action, args) -> { ok, reason? }:
        invite { userId, role? }, accept { userId }, decline { userId }, leave {},
        kick { userId }, setRole { userId, role }

    Inviting a friend who is on another server of the game goes through PartyCrossServer
    (MessagingService + teleport). Such an invite is stored in `invites` with Remote = true
    and no From player; accepting it teleports the player to the inviter's server, where
    the normal accept() runs on arrival.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local PartyCrossServer = require(script.Parent.PartyCrossServer)
local GameEvents = require(script.Parent.Parent.GameEvents)

local K = Locale.token
local P = Config.Party

local PartyService = {}

local parties = {} -- [owner] = { Members = { [member] = role }, Order = { member, ... } }
local memberOf = {} -- [member] = owner
-- [target] = { [fromUserId] = { From = player, Role = role, Expires = clock } }
-- or, from another server: { Remote = true, FromName, CompanyName, Role, JobId, Expires = clock }
local invites = {}
local lastAction = {}

local notifyRemote, inviteRemote

local function notify(player, token)
    if notifyRemote and player.Parent then
        notifyRemote:FireClient(player, token)
    end
end

local function playerById(userId)
    return type(userId) == "number" and Players:GetPlayerByUserId(userId) or nil
end

-- Lookups ----------------------------------------------------------------------------------

function PartyService.ownerOf(player)
    return memberOf[player]
end

function PartyService.roleOf(player)
    local owner = memberOf[player]
    if owner then
        return parties[owner] and parties[owner].Members[player]
    end
    if parties[player] and next(parties[player].Members) then
        return "Owner"
    end
    return nil
end

-- The company whose office / staff / computer this player works with.
function PartyService.hqOwner(player)
    local owner = memberOf[player]
    if owner and PartyService.roleOf(player) == "CoOwner" then
        return owner
    end
    return player
end

-- The company whose opened areas this player may enter and gets cars in.
function PartyService.areaOwner(player)
    return memberOf[player] or player
end

function PartyService.members(owner)
    local party = parties[owner]
    local list = {}
    if party then
        for _, member in party.Order do
            if party.Members[member] then
                table.insert(list, member)
            end
        end
    end
    return list
end

-- What the client shows (StateService key "Party").
function PartyService.state(player)
    local owner = memberOf[player] or player
    local party = parties[owner]
    local members = {}
    if party then
        for _, member in PartyService.members(owner) do
            table.insert(members, { UserId = member.UserId, Name = member.DisplayName, Role = party.Members[member] })
        end
    end
    local pending = {}
    for userId, invite in invites[player] or {} do
        if invite.Remote and invite.Expires > os.clock() then
            table.insert(pending, { UserId = userId, Name = invite.FromName, Role = invite.Role, CrossServer = true })
        elseif not invite.Remote and invite.Expires > os.clock() and invite.From.Parent then
            table.insert(pending, { UserId = userId, Name = invite.From.DisplayName, Role = invite.Role })
        end
    end
    local ownerData = DataService.get(owner)
    return {
        Role = PartyService.roleOf(player) or "Solo",
        OwnerId = owner.UserId,
        OwnerName = owner.DisplayName,
        CompanyName = ownerData and ownerData.Company and ownerData.Company.Name or "",
        Members = members,
        Invites = pending,
        Max = P.MaxMembers,
        WorkerShare = P.WorkerShare,
    }
end

-- Changes ----------------------------------------------------------------------------------

local function changed(players)
    for _, player in players do
        if player.Parent then
            GameEvents.fire("PartyChanged", player)
        end
    end
end

local function everyone(owner)
    local list = { owner }
    for _, member in PartyService.members(owner) do
        table.insert(list, member)
    end
    return list
end

local function applyAttributes(member)
    local owner = memberOf[member]
    local role = owner and parties[owner] and parties[owner].Members[member]
    member:SetAttribute("PartyOwner", if owner then owner.UserId else nil)
    member:SetAttribute("PartyRole", role)
    member:SetAttribute("HQPlot", if role == "CoOwner" then owner:GetAttribute("Plot") else nil)
end

local function removeMember(owner, member)
    local party = parties[owner]
    if not party or not party.Members[member] then
        return
    end
    party.Members[member] = nil
    local index = table.find(party.Order, member)
    if index then
        table.remove(party.Order, index)
    end
    memberOf[member] = nil
    if member.Parent then
        applyAttributes(member)
    end
    if not next(party.Members) then
        parties[owner] = nil
        if owner.Parent then
            owner:SetAttribute("PartyRole", nil)
        end
    end
end

local function disband(owner)
    local before = everyone(owner)
    for _, member in PartyService.members(owner) do
        removeMember(owner, member)
        notify(member, K("party.disbanded"))
    end
    parties[owner] = nil
    changed(before)
end

local function join(owner, member, role)
    local party = parties[owner]
    if not party then
        party = { Members = {}, Order = {} }
        parties[owner] = party
    end
    party.Members[member] = role
    table.insert(party.Order, member)
    memberOf[member] = owner
    owner:SetAttribute("PartyRole", "Owner")
    applyAttributes(member)
    changed(everyone(owner))
end

-- Ticket money of a member: how much goes to the owner's company and how much they keep.
-- Returns ownerPlayer?, ownerAmount, keepAmount.
function PartyService.splitReward(player, amount)
    local owner = memberOf[player]
    if not owner or not owner.Parent then
        return nil, 0, amount
    end
    local role = PartyService.roleOf(player)
    if role == "CoOwner" then
        return owner, amount, 0
    end
    local keep = math.floor(amount * P.WorkerShare + 0.5)
    return owner, amount - keep, keep
end

-- Actions ------------------------------------------------------------------------------------

local ACTIONS = {}

-- The invited userId is not on this server: same owner-side checks as a normal invite,
-- then PartyCrossServer publishes it (friends only, rate limited).
local function inviteCrossServer(player, userId, role)
    if memberOf[player] then
        return false, K("party.reason.you_are_member")
    end
    if #PartyService.members(player) >= P.MaxMembers then
        return false, K("party.reason.full", { n = P.MaxMembers })
    end
    local data = DataService.get(player)
    return PartyCrossServer.sendInvite(player, userId, role, data and data.Company and data.Company.Name or "")
end

local function isUserId(value)
    return type(value) == "number" and value > 0 and value == math.floor(value)
end

function ACTIONS.invite(player, args)
    local target = playerById(args.userId)
    local role = if args.role == "CoOwner" then "CoOwner" else "Worker"
    if not target and isUserId(args.userId) and args.userId ~= player.UserId then
        return inviteCrossServer(player, args.userId, role)
    end
    if not target or target == player then
        return false, K("party.reason.no_player")
    end
    if memberOf[player] then
        return false, K("party.reason.you_are_member")
    end
    if memberOf[target] or (parties[target] and next(parties[target].Members)) then
        return false, K("party.reason.busy", { name = target.DisplayName })
    end
    if #PartyService.members(player) >= P.MaxMembers then
        return false, K("party.reason.full", { n = P.MaxMembers })
    end
    invites[target] = invites[target] or {}
    invites[target][player.UserId] = { From = player, Role = role, Expires = os.clock() + P.InviteSeconds }
    local data = DataService.get(player)
    inviteRemote:FireClient(target, {
        UserId = player.UserId,
        Name = player.DisplayName,
        CompanyName = data and data.Company and data.Company.Name or "",
        Role = role,
        Seconds = P.InviteSeconds,
    })
    changed({ target })
    return true, K("party.invite_sent", { name = target.DisplayName })
end

-- Accepting an invite from another server: travel there. The inviter's server runs the
-- normal accept() when the player arrives (PartyCrossServer -> arrived below).
local function acceptCrossServer(player, list, userId, invite)
    if invite.Expires < os.clock() then
        list[userId] = nil
        return false, K("party.reason.expired")
    end
    if memberOf[player] then
        return false, K("party.reason.leave_first")
    end
    if parties[player] and next(parties[player].Members) then
        return false, K("party.reason.has_members")
    end
    local ok, reason = PartyCrossServer.teleportTo(player, invite)
    if ok then
        list[userId] = nil
    end
    return ok, reason
end

function ACTIONS.accept(player, args)
    local list = invites[player]
    local invite = list and list[args.userId]
    if invite and invite.Remote then
        return acceptCrossServer(player, list, args.userId, invite)
    end
    if not invite or invite.Expires < os.clock() or not invite.From.Parent then
        return false, K("party.reason.expired")
    end
    local owner = invite.From
    list[args.userId] = nil
    if memberOf[player] then
        return false, K("party.reason.leave_first")
    end
    if parties[player] and next(parties[player].Members) then
        return false, K("party.reason.has_members")
    end
    if memberOf[owner] then
        return false, K("party.reason.busy", { name = owner.DisplayName })
    end
    if #PartyService.members(owner) >= P.MaxMembers then
        return false, K("party.reason.full", { n = P.MaxMembers })
    end
    join(owner, player, invite.Role)
    notify(owner, K("party.joined", { name = player.DisplayName }))
    -- co-owners start in the shared office
    if invite.Role == "CoOwner" then
        task.defer(function()
            require(script.Parent.PlotService).teleportHome(player)
        end)
    end
    return true, K("party.you_joined", { name = owner.DisplayName })
end

function ACTIONS.decline(player, args)
    local list = invites[player]
    local invite = list and list[args.userId]
    if list then
        list[args.userId] = nil
    end
    -- A cross-server inviter isn't told: their invite just expires.
    if invite and invite.From and invite.From.Parent then
        notify(invite.From, K("party.declined", { name = player.DisplayName }))
    end
    changed({ player })
    return true
end

function ACTIONS.leave(player)
    local owner = memberOf[player]
    if owner then
        local before = everyone(owner)
        removeMember(owner, player)
        notify(owner, K("party.left", { name = player.DisplayName }))
        changed(before)
        return true, K("party.you_left")
    end
    if parties[player] then
        disband(player)
        return true, K("party.you_disbanded")
    end
    return false, K("party.reason.not_in_party")
end

function ACTIONS.kick(player, args)
    local target = playerById(args.userId)
    if not target or memberOf[target] ~= player then
        return false, K("party.reason.no_player")
    end
    local before = everyone(player)
    removeMember(player, target)
    notify(target, K("party.kicked", { name = player.DisplayName }))
    changed(before)
    return true
end

function ACTIONS.setRole(player, args)
    local target = playerById(args.userId)
    local role = if args.role == "CoOwner" then "CoOwner" elseif args.role == "Worker" then "Worker" else nil
    if not target or memberOf[target] ~= player or not role then
        return false, K("reason.invalid")
    end
    parties[player].Members[target] = role
    applyAttributes(target)
    notify(target, K("party.role_changed", { role = K("party.role." .. role) }))
    changed(everyone(player))
    return true
end

function PartyService.start()
    notifyRemote = Remotes.get("Notify")
    inviteRemote = Remotes.get("PartyInvite")
    Remotes.getFunction("PartyAction").OnServerInvoke = function(player, action, args)
        local now = os.clock()
        if lastAction[player] and now - lastAction[player] < 0.3 then
            return { ok = false, reason = K("reason.wait") }
        end
        lastAction[player] = now
        local handler = type(action) == "string" and ACTIONS[action]
        if not handler then
            return { ok = false, reason = K("reason.invalid") }
        end
        local ok, result, reason = pcall(handler, player, if type(args) == "table" then args else {})
        if not ok then
            warn("[PartyService] " .. action .. ": " .. tostring(result))
            return { ok = false, reason = K("reason.invalid") }
        end
        return { ok = result, reason = reason }
    end

    PartyCrossServer.start({
        notify = notify,
        -- An invite from another server reached a player here: same popup, flagged.
        received = function(target, record)
            invites[target] = invites[target] or {}
            invites[target][record.FromUserId] = record
            inviteRemote:FireClient(target, {
                UserId = record.FromUserId,
                Name = record.FromName,
                CompanyName = record.CompanyName,
                Role = record.Role,
                Seconds = math.floor(record.Seconds),
                CrossServer = true,
            })
            changed({ target })
        end,
        -- A player we invited from another server just landed here: join them normally.
        arrived = function(player, owner, role)
            invites[player] = invites[player] or {}
            invites[player][owner.UserId] = { From = owner, Role = role, Expires = os.clock() + P.InviteSeconds }
            local ok, joined, reason = pcall(ACTIONS.accept, player, { userId = owner.UserId })
            if not ok then
                warn("[PartyService] cross-server join: " .. tostring(joined))
                return
            end
            if reason then
                notify(player, reason)
            end
            if not joined then
                changed({ player })
            end
        end,
    })

    Players.PlayerRemoving:Connect(function(player)
        lastAction[player] = nil
        invites[player] = nil
        local owner = memberOf[player]
        if owner then
            local before = everyone(owner)
            removeMember(owner, player)
            notify(owner, K("party.left", { name = player.DisplayName }))
            changed(before)
        end
        if parties[player] then
            disband(player)
        end
    end)

    -- Owner's office / company / level changes reach the co-owners' screens too.
    local MIRROR = {
        HQChanged = { "HQ", "HQView" },
        CompanyChanged = { "Company" },
        ProgressChanged = { "HQView" },
        UpgradesChanged = { "HQView" },
        MoneyChanged = { "Company" },
    }
    for event, keys in MIRROR do
        GameEvents.on(event, function(player)
            if typeof(player) ~= "Instance" or not parties[player] then
                return
            end
            local StateService = require(script.Parent.StateService)
            for _, member in PartyService.members(player) do
                StateService.markDirty(member, keys)
            end
        end)
    end

    -- Members get a note about the money they brought in, every 20 s at most.
    local earned = {} -- [owner] = { [member] = amount }
    GameEvents.on("PartyEarned", function(owner, member, amount)
        earned[owner] = earned[owner] or {}
        earned[owner][member] = (earned[owner][member] or 0) + amount
    end)
    task.spawn(function()
        while true do
            task.wait(20)
            for owner, list in earned do
                for member, amount in list do
                    if owner.Parent and member.Parent and amount > 0 then
                        notify(owner, K("party.earned", { name = member.DisplayName, amount = Format.money(amount) }))
                    end
                end
            end
            table.clear(earned)
        end
    end)
end

return PartyService
