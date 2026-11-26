--!nonstrict
--[[
    HQService - the player's office building. Every player has their own on the same lot;
    the server owns the data (data.HQ) and the client draws it (Client/HQ/HQRenderer).

    The building's size follows the level (HQLayout.stageFor). Items are bought by placing
    them; machines and workplaces count only while placed (StatService provider below).

    HQAction(action, args) -> { ok, reason?, id? }: place { item, x, z, r }, move { id, x, z, r },
    sell { id }, setLayout { layout }, setStyle { key, value }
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

local CompanyService = require(script.Parent.CompanyService)
local DataService = require(script.Parent.DataService)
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

local function findItem(hq, id)
    for index, item in hq.Items do
        if item.Id == id then
            return item, index
        end
    end
    return nil
end

local ACTIONS = {}

function ACTIONS.place(player, data, args)
    local hq = data.HQ
    local item = type(args.item) == "string" and HQCatalog.Items[args.item]
    local x, z, r = readSpot(args)
    if not item or not x then
        return { ok = false, reason = K("reason.invalid") }
    end
    if data.Level < item.UnlockLevel then
        return { ok = false, reason = K("level.unlocks_at", { level = item.UnlockLevel }) }
    end
    local owned = HQLayout.count(hq, args.item)
    if owned >= HQLayout.maxCount(args.item, data.Level) or #hq.Items >= HQCatalog.MaxItems then
        return { ok = false, reason = K("hq.reason.max") }
    end
    local fits, reason = HQLayout.canPlace(hq, data.Level, args.item, x, z, r)
    if not fits then
        return { ok = false, reason = reason }
    end
    local cost = HQLayout.cost(args.item, owned)
    if not CompanyService.purchase(player, cost, K("tx.office", { name = K("hq.item." .. args.item) })) then
        return { ok = false, reason = K("reason.no_money", { amount = Format.money(cost) }) }
    end
    local id = hq.NextId
    hq.NextId += 1
    table.insert(hq.Items, { Id = id, Item = args.item, X = x, Z = z, R = r })
    changed(player)
    return { ok = true, id = id }
end

function ACTIONS.move(player, data, args)
    local item = findItem(data.HQ, args.id)
    local x, z, r = readSpot(args)
    if not item or not x then
        return { ok = false, reason = K("reason.invalid") }
    end
    local fits, reason = HQLayout.canPlace(data.HQ, data.Level, item.Item, x, z, r, item.Id)
    if not fits then
        return { ok = false, reason = reason }
    end
    item.X, item.Z, item.R = x, z, r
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

local function nearLot(player)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    local centre = HQCatalog.Origin - Vector3.new(0, 0, HQCatalog.Stages[#HQCatalog.Stages].Depth / 2)
    return (root.Position - centre).Magnitude <= Config.HQ.ActionRange
end

local function onAction(player, action, args)
    local now = os.clock()
    if lastAction[player] and now - lastAction[player] < MIN_ACTION_SECONDS then
        return { ok = false, reason = K("reason.wait") }
    end
    lastAction[player] = now
    local handler = type(action) == "string" and ACTIONS[action]
    local data = DataService.get(player)
    if not handler or not data or not data.Company then
        return { ok = false, reason = K("reason.invalid") }
    end
    if not nearLot(player) then
        return { ok = false, reason = K("reason.go_to_office") }
    end
    return handler(player, data, if type(args) == "table" then args else {})
end

-- Sent to the client (StateService key "HQ").
function HQService.getState(player)
    local hq = DataService.get(player).HQ
    return { Layout = hq.Layout, Style = hq.Style, Items = hq.Items }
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

    Remotes.getFunction("HQAction").OnServerInvoke = onAction
    Players.PlayerRemoving:Connect(function(player)
        lastAction[player] = nil
    end)
end

return HQService
