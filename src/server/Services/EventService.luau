--!nonstrict
--[[
    EventService - city events (late game). Every Config.Events.IntervalSeconds one event
    runs for DurationSeconds in one area: more cars there, bigger rewards, and in the
    concert event VIP cars. Only players at the event's UnlockLevel get the effects; the
    others see the banner with the level it opens at.

    State is public on Workspace attributes so every client can draw the banner:
      CityEvent (type id or ""), CityEventArea, CityEventEnds (server time),
      CityEventCenter (Vector3: the hotspot, a busy street of the area; most new cars of
      the event park within Config.Events.HotspotRadius of it - ViolationService) and the
      client draws a beacon there and sends traffic to it.
]]

local CollectionService = game:GetService("CollectionService")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Locale = require(ReplicatedStorage.Shared.Locale)
local PlotLayout = require(ReplicatedStorage.Shared.PlotLayout)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataService = require(script.Parent.DataService)

local E = Config.Events
local K = Locale.token

local EventService = {}

local typesById = {}
for _, eventType in E.Types do
    typesById[eventType.Id] = eventType
end

local random = Random.new()
local active = nil -- { Type, Area, Ends }

local function levelOf(player)
    local dev = player:GetAttribute("DevLevel") -- Studio test hook, as in ViolationService
    if dev and game:GetService("RunService"):IsStudio() then
        return dev
    end
    local data = DataService.get(player)
    return data and data.Level or 1
end

-- The running event, if this player gets its effects.
function EventService.forPlayer(player)
    if not active or Workspace:GetServerTimeNow() > active.Ends then
        return nil
    end
    if levelOf(player) < active.Type.UnlockLevel then
        return nil
    end
    return active
end

local areaTicketMultiplier = {}
for _, area in Config.Company.Areas do
    areaTicketMultiplier[area.Id] = area.TicketMultiplier or 1
end

-- Every ticket reward goes through here: the area (farther areas pay better) times a
-- running city event in that area.
function EventService.rewardMultiplier(player, areaId)
    local multiplier = areaTicketMultiplier[areaId or "CityCenter"] or 1
    local event = EventService.forPlayer(player)
    if event and event.Area == areaId then
        multiplier *= event.Type.RewardMultiplier
    end
    -- timed money boost (daily reward / Starter Pack)
    local ok, boost = pcall(function()
        return require(script.Parent.EconomyService).moneyMultiplier(player)
    end)
    if ok and type(boost) == "number" then
        multiplier *= boost
    end
    return multiplier
end

function EventService.carMultiplier(player)
    local event = EventService.forPlayer(player)
    return if event then event.Type.CarMultiplier else 1
end

-- The hotspot of an event in an area: the parking spot with the most other spots around
-- it, out of a few random ones (so it is a busy street, and a different one each time).
-- The HQ Park (the six company plots and the streets between them) is home, not a venue.
local hqMinX, hqMaxX, hqMinZ, hqMaxZ = math.huge, -math.huge, math.huge, -math.huge
do
    local margin = E.HotspotAwayFromHQ or 60
    for _, centre in PlotLayout.Centres do
        hqMinX = math.min(hqMinX, centre.X - PlotLayout.BlockSize.X / 2 - margin)
        hqMaxX = math.max(hqMaxX, centre.X + PlotLayout.BlockSize.X / 2 + margin)
        hqMinZ = math.min(hqMinZ, centre.Z - PlotLayout.BlockSize.Y / 2 - margin)
        hqMaxZ = math.max(hqMaxZ, centre.Z + PlotLayout.BlockSize.Y / 2 + margin)
    end
end
local function inHQPark(position)
    return position.X >= hqMinX and position.X <= hqMaxX and position.Z >= hqMinZ and position.Z <= hqMaxZ
end

local function hotspotIn(area)
    local spots = {}
    for _, spot in CollectionService:GetTagged(Config.Violations.SpotTag) do
        if spot:IsA("BasePart") and (spot:GetAttribute("AreaId") or "CityCenter") == area and not inHQPark(spot.Position) then
            table.insert(spots, spot.Position)
        end
    end
    if #spots == 0 then
        return nil
    end
    local radius = E.HotspotRadius or 110
    local best, bestCount = nil, -1
    for _ = 1, math.min(12, #spots) do
        local candidate = spots[random:NextInteger(1, #spots)]
        local count = 0
        for _, other in spots do
            if (other - candidate).Magnitude <= radius then
                count += 1
            end
        end
        if count > bestCount then
            best, bestCount = candidate, count
        end
    end
    return best
end

local function setState(event)
    if event and not event.Center then
        event.Center = hotspotIn(event.Area)
    end
    active = event
    Workspace:SetAttribute("CityEvent", if event then event.Type.Id else "")
    Workspace:SetAttribute("CityEventArea", if event then event.Area else "")
    Workspace:SetAttribute("CityEventEnds", if event then event.Ends else 0)
    Workspace:SetAttribute("CityEventCenter", if event then event.Center else nil)
end

local function startEvent()
    -- only events that someone on the server can take part in
    local highest = 0
    for _, player in Players:GetPlayers() do
        highest = math.max(highest, levelOf(player))
    end
    local pool = {}
    for _, eventType in E.Types do
        if eventType.UnlockLevel <= highest then
            table.insert(pool, eventType)
        end
    end
    if #pool == 0 then
        return
    end
    local eventType = pool[random:NextInteger(1, #pool)]
    -- an area that someone who gets the event has opened (a locked district would be an
    -- event nobody can reach)
    local open = {}
    for _, player in Players:GetPlayers() do
        if levelOf(player) >= eventType.UnlockLevel then
            local ok, areas = pcall(function()
                return require(script.Parent.CompanyService).unlockedAreas(player)
            end)
            for id in if ok and type(areas) == "table" then areas else { CityCenter = true } do
                open[id] = true
            end
        end
    end
    local choices = {}
    for _, id in eventType.Areas do
        if open[id] then
            table.insert(choices, id)
        end
    end
    if #choices == 0 then
        choices = eventType.Areas
    end
    local area = choices[random:NextInteger(1, #choices)]
    setState({ Type = eventType, Area = area, Ends = Workspace:GetServerTimeNow() + E.DurationSeconds })
    local notify = Remotes.get("Notify")
    for _, player in Players:GetPlayers() do
        if levelOf(player) >= eventType.UnlockLevel then
            notify:FireClient(player, K("event.started", { name = K("event." .. eventType.Id .. ".name"), area = K("area." .. area) }))
        end
    end
end

function EventService.start()
    setState(nil)
    -- Studio test hook: set Workspace attribute DevEvent = "Rush:CityCenter" ("" ends it).
    if game:GetService("RunService"):IsStudio() then
        Workspace:GetAttributeChangedSignal("DevEvent"):Connect(function()
            local value = Workspace:GetAttribute("DevEvent") or ""
            local id, area = string.match(value, "^(%w+):?(%w*)$")
            if id and typesById[id] then
                EventService.debugStart(id, if area ~= "" then area else nil)
            else
                setState(nil)
            end
        end)
    end
    task.spawn(function()
        task.wait(E.FirstDelaySeconds)
        while true do
            startEvent()
            task.wait(E.DurationSeconds)
            setState(nil)
            task.wait(math.max(E.IntervalSeconds - E.DurationSeconds, 30))
        end
    end)
end

-- Studio test hook: EventService.debugStart("Rush", "CityCenter")
function EventService.debugStart(id, area)
    local eventType = typesById[id]
    if eventType then
        setState({ Type = eventType, Area = area or eventType.Areas[1], Ends = Workspace:GetServerTimeNow() + E.DurationSeconds })
    end
end

return EventService
