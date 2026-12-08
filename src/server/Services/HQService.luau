--!nonstrict
--[[
    HQService - the player's office building. Every player has their own on the same lot;
    the server owns the data (data.HQ) and the client draws it (Client/HQ/HQRenderer).

    The building's size follows the level (HQLayout.stageFor). Items are bought by placing
    them; machines and workplaces count only while placed (StatService provider below).

    HQAction(action, args) -> { ok, reason?, id? }: place { item, x, z, r, f }, autoPlace
    { item, f? }, move { id, x, z, r, f? }, sell { id }, setLayout { layout }, setStyle { key, value },
    moveComputer { x, z, r } (the computer desk, saved as hq.Computer; PlotService moves the model)
    f = the floor (1..3 inside, 0 = the front yard; see Shared/HQLayout).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local HQCatalog = require(Shared.HQCatalog)
local HQLayout = require(Shared.HQLayout)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)
local PlotLayout = require(Shared.PlotLayout)

local CompanyService = require(script.Parent.CompanyService)
local DataService = require(script.Parent.DataService)
local MovementGuard = require(script.Parent.MovementGuard)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local K = Locale.token
local MIN_ACTION_SECONDS = 0.08
local GRID_LIMIT = 100 -- sanity limit for coordinates from the client

local HQService = {}

local lastAction = {} -- [player] = os.clock()

local function changed(player)
    GameEvents.fire("HQChanged", player)
    StatService.refresh(player)
end

local function isCell(value)
    return type(value) == "number" and value % 1 == 0 and math.abs(value) <= GRID_LIMIT
end

local function readSpot(args)
    if not isCell(args.x) or not isCell(args.z) or not isCell(args.r) or args.r < 0 or args.r > 3 then
        return nil
    end
    return args.x, args.z, args.r
end

-- The floor from the client: nil (= the item's usual place) or 0..#HQCatalog.Floors.
local function readFloor(args, itemId)
    local floor = args.f
    if floor == nil then
        return HQCatalog.defaultFloor(itemId)
    end
    if type(floor) ~= "number" or floor % 1 ~= 0 or floor < 0 or floor > #HQCatalog.Floors then
        return nil
    end
    return floor
end

local function findItem(hq, id)
    for index, item in hq.Items do
        if item.Id == id then
            return item, index
        end
    end
    return nil
end

-- The building got smaller (it grows up now), a staircase, a side door, a smaller yard: once
-- per save, move every item that no longer fits to a free spot (any floor), or refund it in full.
-- Also every time the storey count changes (hq.LayoutFloors): the open stairs take ground-floor
-- cells at level 20, and a rebirth takes the upper storeys away.
local LAYOUT_VERSION = 6 -- 4: the staircase replaced the lift, 5: the yard starts further out,
-- 6: 3 storeys (20 / 30), open stairs in an atrium instead of the U-stair (12/2026)
local function fixIndoorItems(player, hq, level)
    local floors = HQLayout.floorsFor(level)
    if hq.LayoutV == LAYOUT_VERSION and hq.LayoutFloors == floors then
        return false
    end
    hq.LayoutV = LAYOUT_VERSION
    hq.LayoutFloors = floors
    local moved = false
    local index = 1
    while index <= #hq.Items do
        local item = hq.Items[index]
        local definition = HQCatalog.Items[item.Item]
        if not definition then
            table.remove(hq.Items, index)
            moved = true
            continue
        end
        if definition.Outdoor then
            index += 1
            continue
        end
        local floor = HQLayout.floorOf(item)
        if HQLayout.canPlace(hq, level, item.Item, item.X, item.Z, item.R, item.Id, floor) then
            item.F = floor
            index += 1
            continue
        end
        -- look for a new place without the item itself in the way
        table.remove(hq.Items, index)
        local x, z, r, f = HQLayout.autoSpot(hq, level, item.Item, floor)
        moved = true
        if x then
            item.X, item.Z, item.R, item.F = x, z, r, f
            table.insert(hq.Items, index, item)
            index += 1
        else
            CompanyService.refundPurchase(player, HQLayout.cost(item.Item, 0), K("tx.sold", { name = K("hq.item." .. item.Item) }))
        end
    end
    return moved
end

-- Garage bays used to be built inside the office. Move any that are not in an outdoor slot
-- to a free one (or sell them back if every slot is taken), so old saves keep working.
local function fixOutdoorItems(player, hq, level)
    local moved = false
    if level and fixIndoorItems(player, hq, level) then
        moved = true
    end
    -- The facade list changed (Basic removed, Glass first): old 1 Basic / 2 Windows / 3 Glass.
    -- FacadeV is not in the default data on purpose, so only old saves are remapped.
    if hq.FacadeV == nil then
        local old = hq.Style.Facade
        if old == 1 or old == 3 then
            hq.Style.Facade = 1 -- Basic and Glass -> Glass
        end
        hq.FacadeV = 2
        moved = old ~= nil and old ~= 2
    end
    -- A moved computer desk that no longer fits (a rebirth shrank the office) goes back home.
    if level and hq.Computer then
        local x, z, r = HQLayout.computerSpot(hq)
        if not HQLayout.canPlace(hq, level, HQCatalog.ComputerItem, x, z, r, nil, 1) then
            hq.Computer = nil
            moved = true
        end
    end
    for index = #hq.Items, 1, -1 do
        local item = hq.Items[index]
        local definition = HQCatalog.Items[item.Item]
        if definition and definition.Outdoor and not HQLayout.slotIndex(item.X, item.Z, item.R) then
            local slotIndex = HQLayout.freeSlot(hq)
            local slot = slotIndex and HQCatalog.GarageSlots[slotIndex]
            if slot then
                item.X, item.Z, item.R = slot.X, slot.Z, slot.R
            else
                table.remove(hq.Items, index)
                CompanyService.refundPurchase(player, HQLayout.cost(item.Item, 0), K("tx.sold", { name = K("hq.item." .. item.Item) }))
            end
            moved = true
        end
    end
    return moved
end

local ACTIONS = {}

function ACTIONS.place(player, data, args)
    local hq = data.HQ
    -- the computer desk is moved (moveComputer), never bought
    local item = type(args.item) == "string" and args.item ~= HQCatalog.ComputerItem and HQCatalog.Items[args.item]
    local x, z, r = readSpot(args)
    local floor = item and readFloor(args, args.item)
    if not item or not x or not floor then
        return { ok = false, reason = K("reason.invalid") }
    end
    if data.Level < item.UnlockLevel then
        return { ok = false, reason = K("level.unlocks_at", { level = item.UnlockLevel }) }
    end
    local owned = HQLayout.count(hq, args.item)
    if owned >= HQLayout.maxCount(args.item, data.Level) or #hq.Items >= HQCatalog.MaxItems then
        return { ok = false, reason = K("hq.reason.max") }
    end
    local fits, reason = HQLayout.canPlace(hq, data.Level, args.item, x, z, r, nil, floor)
    if not fits then
        return { ok = false, reason = reason }
    end
    local cost = HQLayout.cost(args.item, owned)
    if not CompanyService.purchase(player, cost, K("tx.office", { name = K("hq.item." .. args.item) })) then
        return { ok = false, reason = K("reason.no_money", { amount = Format.money(cost) }) }
    end
    local id = hq.NextId
    hq.NextId += 1
    table.insert(hq.Items, { Id = id, Item = args.item, X = x, Z = z, R = r, F = if item.Outdoor then nil else floor })
    changed(player)
    return { ok = true, id = id }
end

-- One tap / one step: the server picks the spot (HQLayout.autoSpot), then places as usual.
-- f (optional) = the floor to try first.
function ACTIONS.autoPlace(player, data, args)
    local itemId = type(args.item) == "string" and args.item ~= HQCatalog.ComputerItem and HQCatalog.Items[args.item] and args.item
    if not itemId then
        return { ok = false, reason = K("reason.invalid") }
    end
    local preferred = if type(args.f) == "number" and args.f % 1 == 0 then args.f else nil
    local x, z, r, floor = HQLayout.autoSpot(data.HQ, data.Level, itemId, preferred)
    if not x then
        return { ok = false, reason = K("hq.reason.full") }
    end
    return ACTIONS.place(player, data, { item = itemId, x = x, z = z, r = r, f = floor })
end

function ACTIONS.move(player, data, args)
    local item = findItem(data.HQ, args.id)
    local x, z, r = readSpot(args)
    if not item or not x then
        return { ok = false, reason = K("reason.invalid") }
    end
    local floor = if args.f == nil then HQLayout.floorOf(item) else readFloor(args, item.Item)
    if not floor then
        return { ok = false, reason = K("reason.invalid") }
    end
    local fits, reason = HQLayout.canPlace(data.HQ, data.Level, item.Item, x, z, r, item.Id, floor)
    if not fits then
        return { ok = false, reason = reason }
    end
    item.X, item.Z, item.R = x, z, r
    if not HQCatalog.Items[item.Item].Outdoor then
        item.F = floor
    end
    changed(player)
    return { ok = true }
end

function ACTIONS.moveComputer(player, data, args)
    local x, z, r = readSpot(args)
    if not x then
        return { ok = false, reason = K("reason.invalid") }
    end
    local fits, reason = HQLayout.canPlace(data.HQ, data.Level, HQCatalog.ComputerItem, x, z, r, nil, 1)
    if not fits then
        return { ok = false, reason = reason }
    end
    data.HQ.Computer = { X = x, Z = z, R = r }
    changed(player)
    return { ok = true }
end

function ACTIONS.sell(player, data, args)
    local hq = data.HQ
    local item, index = findItem(hq, args.id)
    if not item then
        return { ok = false, reason = K("hq.reason.no_item") }
    end
    local owned = HQLayout.count(hq, item.Item)
    if item.Item == "Workstation" and CompanyService.employeeCount(player) >= owned then
        return { ok = false, reason = K("hq.reason.workstation_used") }
    end
    if item.Item == "GarageBay" and CompanyService.vehicleCount(player) >= owned then
        return { ok = false, reason = K("hq.reason.garage_used") }
    end
    table.remove(hq.Items, index)
    CompanyService.refundPurchase(player, HQLayout.sellPrice(item.Item, owned), K("tx.sold", { name = K("hq.item." .. item.Item) }))
    changed(player)
    return { ok = true }
end

function ACTIONS.setLayout(player, data, args)
    local layout = type(args.layout) == "number" and HQCatalog.Layouts[args.layout]
    if not layout then
        return { ok = false, reason = K("reason.invalid") }
    end
    if data.Level < layout.UnlockLevel then
        return { ok = false, reason = K("level.unlocks_at", { level = layout.UnlockLevel }) }
    end
    if not HQLayout.layoutFits(data.HQ, args.layout) then
        return { ok = false, reason = K("hq.reason.layout_blocked") }
    end
    data.HQ.Layout = args.layout
    changed(player)
    return { ok = true, reason = K("unlock.layout", { name = K("hq.layout." .. layout.Id) }) }
end

function ACTIONS.setStyle(player, data, args)
    local style = type(args.key) == "string" and HQCatalog.Styles[args.key]
    local option = style and type(args.value) == "number" and style[args.value]
    if not option then
        return { ok = false, reason = K("reason.invalid") }
    end
    if data.Level < option.UnlockLevel then
        return { ok = false, reason = K("level.unlocks_at", { level = option.UnlockLevel }) }
    end
    data.HQ.Style[args.key] = args.value
    changed(player)
    return { ok = true }
end

-- Building works on the plot of the office the player builds in (own, or the party
-- owner's for a co-owner).
local function nearLot(player, owner)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    local plot = (owner or player):GetAttribute("Plot")
    local fromOrigin = Vector3.new(0, 0, -HQCatalog.Stages[#HQCatalog.Stages].Depth / 2)
    local centre = if plot then PlotLayout.point(plot, fromOrigin) else HQCatalog.Origin + fromOrigin
    return (root.Position - centre).Magnitude <= Config.HQ.ActionRange and MovementGuard.trusted(player)
end

-- A co-owner builds in the party owner's office with the shared company money.
local function targetOf(player)
    local ok, owner = pcall(function()
        return require(script.Parent.PartyService).hqOwner(player)
    end)
    return if ok and owner and owner.Parent and DataService.get(owner) then owner else player
end

local function onAction(player, action, args)
    local now = os.clock()
    if lastAction[player] and now - lastAction[player] < MIN_ACTION_SECONDS then
        return { ok = false, reason = K("reason.wait") }
    end
    lastAction[player] = now
    local handler = type(action) == "string" and ACTIONS[action]
    local target = targetOf(player)
    local data = DataService.get(target)
    if not handler or not data or not data.Company then
        return { ok = false, reason = K("reason.invalid") }
    end
    if fixOutdoorItems(target, data.HQ, data.Level) then
        changed(target)
    end
    if not nearLot(player, target) then
        return { ok = false, reason = K("reason.go_to_office") }
    end
    return handler(target, data, if type(args) == "table" then args else {})
end

-- Sent to the client (StateService key "HQ").
function HQService.getState(player)
    local data = DataService.get(player)
    local hq = data.HQ
    if fixOutdoorItems(player, hq, data.Level) then
        task.defer(changed, player)
    end
    return { Layout = hq.Layout, Style = hq.Style, Items = hq.Items, Computer = hq.Computer, Fixups = hq.Fixups }
end

-- The map's spawn pad is in the middle of the lot, where buildings will stand. Move the
-- spawn to the pavement in front and hide the pad - only at run time, the map is untouched.
local function moveSpawn()
    local pad = Workspace:FindFirstChild("CitySpawn")
    if pad then
        pad.Enabled = false
        for _, part in { pad, table.unpack(pad:GetDescendants()) } do
            if part:IsA("BasePart") then
                part.Transparency = 1
                part.CanCollide = false
                part.CanQuery = false
            elseif part:IsA("BillboardGui") then
                part.Enabled = false
            end
        end
    end
    local spawn = Instance.new("SpawnLocation")
    spawn.Name = "HQSpawn"
    spawn.Size = Vector3.new(14, 0.2, 5)
    spawn.CFrame = CFrame.lookAlong(Config.HQ.SpawnPosition, Vector3.zAxis)
    spawn.Anchored = true
    spawn.CanCollide = false
    spawn.Transparency = 1
    spawn.Duration = 0
    spawn.Neutral = true
    spawn.Parent = Workspace
end

function HQService.start()
    moveSpawn()

    StatService.addProvider(function(player)
        local data = DataService.get(player)
        local effects = {}
        for _, placed in if data then data.HQ.Items else {} do
            local item = HQCatalog.Items[placed.Item]
            for stat, effect in item and item.Effects or {} do
                local total = effects[stat] or { Add = 0, Bonus = 0 }
                total.Add += effect.Add or 0
                total.Bonus += effect.Bonus or 0
                effects[stat] = total
            end
        end
        return effects
    end)

    -- A new storey (level 20 / 30) brings the open stairs into the ground floor: move what
    -- stands there right away instead of on the next build action.
    GameEvents.on("LevelUp", function(player)
        local data = DataService.get(player)
        if data and data.HQ and fixOutdoorItems(player, data.HQ, data.Level) then
            changed(player)
        end
    end)

    Remotes.getFunction("HQAction").OnServerInvoke = onAction
    Players.PlayerRemoving:Connect(function(player)
        lastAction[player] = nil
    end)
end

return HQService
