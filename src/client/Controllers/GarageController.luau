--!nonstrict
--[[
    GarageController - the company's cars (Computer > Vehicles) stand parked in the garage
    bays of the HQ lot, one car per bay, so buying a bay and a car shows up in the world.

    Drawn on this client only, with the city's own car bodies (ReplicatedStorage.TrafficKit,
    built by TrafficService). The bays come from ClientState "HQ"; the car list is not in the
    light "Company" state, so it is read with CompanyGet whenever the company's Version moves
    (at most once a second). The cars are decoration: no collision, no prompts. Rebuilt only
    when the cars or the bays change.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ClientState = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("ClientState"))
local HQLabels = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("HQLabels"))

local GarageController = {}

-- Vehicle type -> city car body (TrafficKit names). Var_* bodies face +Z, nose to the
-- bay's back stop.
local BODY = {
    Compact = "Var_Small_Yellow",
    Sedan = "Var_Medium_White",
    Van = "Var_Small_Silver",
}
local FALLBACK = "Var_Medium_White"
local SCALE = Config.Violations.CarScale or 0.75

local folder = nil
local lastKey = nil
local vehicles = {} -- the company's cars, from CompanyGet
local seenVersion = nil
local fetching = false

-- Bays in slot order: { CFrame } of each placed garage bay.
local function bays(hq)
    local list = {}
    for index, item in HQLayout.slotsTaken(hq) do
        if item.Item == "GarageBay" then
            table.insert(list, { Index = index, Item = item })
        end
    end
    table.sort(list, function(a, b)
        return a.Index < b.Index
    end)
    return list
end

local function bodyFor(kit, typeId)
    return kit:FindFirstChild(BODY[typeId] or FALLBACK) or kit:FindFirstChild(FALLBACK)
end

local function rebuild()
    local hq = ClientState.get("HQ")
    local kit = ReplicatedStorage:FindFirstChild("TrafficKit")
    if not hq or not hq.Items or not kit then
        return
    end
    local list = bays(hq)
    -- what is drawn: plot + bays + cars (id/type); nothing else needs a rebuild
    local parts = { tostring(PlotLayout.myTransform()) }
    for _, bay in list do
        table.insert(parts, bay.Index)
    end
    for _, vehicle in vehicles do
        table.insert(parts, tostring(vehicle.Id) .. ":" .. tostring(vehicle.TypeId))
    end
    local key = table.concat(parts, "|")
    if key == lastKey then
        return
    end
    lastKey = key

    if folder then
        folder:Destroy()
    end
    folder = Instance.new("Folder")
    folder.Name = "GarageCars"
    for i, bay in list do
        local vehicle = vehicles[i]
        local source = vehicle and bodyFor(kit, vehicle.TypeId)
        local item = bay.Item
        local ground = PlotLayout.myToWorld(HQLayout.worldCFrame("GarageBay", item.X, item.Z, item.R))
        if not vehicle then
            -- an empty bay says what it is for
            local anchor = Instance.new("Part")
            anchor.Name = "EmptyBay"
            anchor.Size = Vector3.new(1, 1, 1)
            anchor.Transparency = 1
            anchor.Anchored = true
            anchor.CanCollide = false
            anchor.CanTouch = false
            anchor.CanQuery = false
            anchor.CFrame = ground + Vector3.new(0, 2.5, 0)
            local gui = Instance.new("BillboardGui")
            gui.Size = UDim2.fromScale(10, 1.6) -- studs: shrinks with distance
            gui.MaxDistance = 60
            gui.LightInfluence = 0
            gui.Adornee = anchor
            gui.Parent = anchor
            HQLabels.add(gui) -- only on the own plot
            local label = Instance.new("TextLabel")
            label.BackgroundTransparency = 1
            label.Size = UDim2.fromScale(1, 1)
            label.Font = Enum.Font.GothamBlack
            label.TextScaled = true
            label.TextColor3 = Color3.fromRGB(255, 200, 70)
            label.TextStrokeTransparency = 0.35
            Locale.bind(label, "Text", Locale.token("office.garage_buy_car"))
            label.Parent = gui
            anchor.Parent = folder
        end
        if source then
            local body = source:Clone()
            body.Size = source.Size * SCALE
            body.Anchored = true
            body.CanCollide = false
            body.CanTouch = false
            body.CanQuery = false
            body.CastShadow = true
            -- centred in the bay (nose just short of the wheel stop at +Z), wheels on the asphalt
            local turn = if body:GetAttribute("FacesPlusZ") then CFrame.identity else CFrame.Angles(0, math.pi, 0)
            body.CFrame = ground * CFrame.new(0, body.Size.Y / 2 + 0.08, 0) * turn
            body.Name = "Car_" .. tostring(vehicle.Plate or vehicle.Id)
            body.Parent = folder
        end
    end
    folder.Parent = Workspace
end

-- Reads the car list again when the company changed (bought, sold or a new owner's lot).
local function refreshVehicles()
    local company = ClientState.get("Company")
    local version = company and company.Version
    if fetching or version == nil or version == seenVersion then
        return
    end
    fetching = true
    seenVersion = version
    task.spawn(function()
        local ok, snapshot = pcall(function()
            return Remotes.getFunction("CompanyGet"):InvokeServer()
        end)
        if ok and type(snapshot) == "table" and type(snapshot.Vehicles) == "table" then
            vehicles = snapshot.Vehicles
            rebuild()
        end
        task.wait(1)
        fetching = false
        refreshVehicles() -- a change that came in meanwhile
    end)
end

function GarageController.start()
    ClientState.observe("HQ", rebuild)
    ClientState.observe("Company", refreshVehicles)
    ClientState.observe("HQView", function()
        seenVersion = nil -- party co-owners see the owner's lot and cars
        refreshVehicles()
        rebuild()
    end)
    task.spawn(function()
        -- the kit is made by the server at start; draw once it is there
        if ReplicatedStorage:WaitForChild("TrafficKit", 60) then
            lastKey = nil
            rebuild()
        end
    end)
end

return GarageController
