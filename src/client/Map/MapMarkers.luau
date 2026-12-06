--!nonstrict
--[[
    MapMarkers - live markers drawn over a MapRenderer: you, other players, illegally
    parked cars, the company HQ and the waypoint. Used by MapController and the phone's
    Map app.

        local layer = MapMarkers.newLayer(viewportFrame, zIndex)
        MapMarkers.update(renderer, layer, { CarSize = 8, PlayerSize = 8, ArrowSize = 18, PinSize = 20,
            ClampWaypoint = true, Names = false, SelectedPlate = "ABC-123", OnCar = function(plate) end })
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local Ui = require(script.Parent.Parent:WaitForChild("Phone"):WaitForChild("Ui"))
local Waypoint = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Waypoint"))

-- Six offices stand in the HQ Park: only the desk computer of this player's own office
-- (or the party owner's office) counts as "mine".
local function isMyComputer(screen)
    local holder = screen:FindFirstAncestorWhichIsA("Model")
    while holder and holder:GetAttribute("PlotIndex") == nil do
        holder = holder:FindFirstAncestorWhichIsA("Model")
    end
    if not holder then
        return true
    end
    local PlotLayout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PlotLayout"))
    return holder:GetAttribute("PlotIndex") == PlotLayout.myPlot()
end
local MapMarkers = {}

-- update() runs every frame for the minimap: keep it free of per-frame lookups and garbage.
-- The parked cars are watched instead of listed with GetChildren each frame, and the marker
-- keys are made once per car.
local watchedFolder, carList, carConnections = nil, {}, {}
local carKeys = setmetatable({}, { __mode = "k" }) -- [car model] = "car<plate>"

local function parkedCars(folder)
    if folder ~= watchedFolder then
        for _, connection in carConnections do
            connection:Disconnect()
        end
        watchedFolder, carConnections = folder, {}
        carList = if folder then folder:GetChildren() else {}
        if folder then
            table.insert(carConnections, folder.ChildAdded:Connect(function(car)
                table.insert(carList, car)
            end))
            table.insert(carConnections, folder.ChildRemoved:Connect(function(car)
                local index = table.find(carList, car)
                if index then
                    -- order doesn't matter: swap with the last one
                    carList[index] = carList[#carList]
                    carList[#carList] = nil
                end
            end))
        end
    end
    return carList
end

local staffController = nil
local function staffPositions()
    if not staffController then
        local controllers = script.Parent.Parent:FindFirstChild("Controllers")
        local module = controllers and controllers:FindFirstChild("StaffController")
        if not module then
            return nil
        end
        local ok, result = pcall(require, module)
        if not ok then
            return nil
        end
        staffController = result
    end
    return staffController.positions()
end

MapMarkers.Colors = {
    Self = Color3.fromRGB(64, 150, 255),
    Player = Color3.fromRGB(245, 245, 247),
    Car = Color3.fromRGB(255, 190, 70),
    Selected = Color3.fromRGB(255, 80, 80),
    HQ = Color3.fromRGB(52, 120, 246),
    Staff = Color3.fromRGB(62, 218, 134), -- your field wardens
    Waypoint = Color3.fromRGB(255, 80, 80),
}
local COLORS = MapMarkers.Colors

-- Pooled markers: frames are reused every update, unseen ones removed.
local Layer = {}
Layer.__index = Layer

function MapMarkers.newLayer(parent, zIndex)
    local frame = Ui.new("Frame", {
        Name = "Markers",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = zIndex or 5,
        Parent = parent,
    })
    return setmetatable({ Frame = frame, Pool = {}, Seen = {} }, Layer)
end

function Layer:begin()
    table.clear(self.Seen)
end

function Layer:get(key, create)
    self.Seen[key] = true
    local marker = self.Pool[key]
    if not marker then
        marker = create()
        marker.Parent = self.Frame
        self.Pool[key] = marker
    end
    marker.Visible = true
    return marker
end

function Layer:finish()
    for key, marker in self.Pool do
        if not self.Seen[key] then
            marker:Destroy()
            self.Pool[key] = nil
        end
    end
end

function MapMarkers.dot(color, size, clickable)
    local dot = Ui.new(if clickable then "TextButton" else "Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        ZIndex = 3,
    })
    if clickable then
        dot.Text = ""
        dot.AutoButtonColor = false
    end
    Ui.corner(dot, size)
    Ui.stroke(dot, Color3.fromRGB(15, 15, 18), 1.5)
    return dot
end

-- You: a blue disc with a white rim and a white heading arrow (the whole thing rotates).
function MapMarkers.arrow(size)
    local disc = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = COLORS.Self,
        BorderSizePixel = 0,
        ZIndex = 6,
    })
    Ui.corner(disc, size)
    Ui.stroke(disc, Color3.new(1, 1, 1), 2.5)
    Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.45),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBlack,
        Text = "\u{25B2}",
        TextSize = math.floor(size * 0.6),
        TextColor3 = Color3.new(1, 1, 1),
        ZIndex = 7,
        Parent = disc,
    })
    return disc
end

function MapMarkers.badge(text, color)
    local badge = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(30, 18),
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBlack,
        Text = text,
        TextSize = 11,
        TextColor3 = Color3.new(1, 1, 1),
        ZIndex = 2,
    })
    Ui.corner(badge, 6)
    Ui.stroke(badge, Color3.new(1, 1, 1), 1.5)
    return badge
end

function MapMarkers.pin(size)
    return Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 1),
        Size = UDim2.fromOffset(size, size),
        BackgroundTransparency = 1,
        Text = "\u{1F4CD}",
        TextSize = size,
        ZIndex = 4,
    })
end

function MapMarkers.label(text, size)
    return Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(200, size + 6),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBlack,
        Text = Locale.upper(text),
        TextSize = size,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = Color3.fromRGB(10, 12, 18),
        TextStrokeTransparency = 0.2,
        TextTransparency = 0.1,
        ZIndex = 1,
    })
end

local function headingDegrees(lookVector)
    return math.deg(math.atan2(lookVector.X, -lookVector.Z))
end

-- World position of a parked car with this plate (client copy, cars are always streamed).
function MapMarkers.carPosition(plate)
    local folder = Workspace:FindFirstChild("Violations")
    if not folder then
        return nil
    end
    for _, car in folder:GetChildren() do
        if car:GetAttribute("Plate") == plate and car.PrimaryPart then
            return car.PrimaryPart.Position
        end
    end
    return nil
end

function MapMarkers.update(renderer, layer, options)
    local player = Players.LocalPlayer
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local viewSize = renderer:viewSize()
    layer:begin()

    local function inView(point, margin)
        return point.X >= -margin and point.Y >= -margin and point.X <= viewSize.X + margin and point.Y <= viewSize.Y + margin
    end

    for index, screen in CollectionService:GetTagged(Config.Company.ComputerTag) do
        if screen:IsA("BasePart") and isMyComputer(screen) then
            local point = renderer:worldToView(screen.Position.X, screen.Position.Z)
            if inView(point, 20) then
                local badge = layer:get("hq" .. index, function()
                    return MapMarkers.badge("HQ", COLORS.HQ)
                end)
                badge.Position = UDim2.fromOffset(point.X, point.Y)
            end
        end
    end

    local violations = Workspace:FindFirstChild("Violations")
    if violations then
        for _, car in parkedCars(violations) do
            local plate = car:GetAttribute("Plate")
            local body = plate and car.PrimaryPart
            if body and not car:GetAttribute("Ticketed") then
                local position = body.Position
                local point = renderer:worldToView(position.X, position.Z)
                if inView(point, 8) then
                    local selected = plate == options.SelectedPlate
                    local key = carKeys[car]
                    if not key then
                        key = "car" .. plate
                        carKeys[car] = key
                    end
                    local dot = layer:get(key, function()
                        local marker = MapMarkers.dot(COLORS.Car, options.CarSize, options.OnCar ~= nil)
                        if options.OnCar then
                            marker.Activated:Connect(function()
                                options.OnCar(plate)
                            end)
                        end
                        return marker
                    end)
                    local size = if selected then options.CarSize + 6 else options.CarSize
                    dot.Size = UDim2.fromOffset(size, size)
                    dot.BackgroundColor3 = if selected then COLORS.Selected else COLORS.Car
                    dot.Position = UDim2.fromOffset(point.X, point.Y)
                end
            end
        end
    end

    -- Your hired field wardens walking their areas (StaffController simulates them).
    local staff = staffPositions()
    if staff then
        for name, position in staff do
            local point = renderer:worldToView(position.X, position.Z)
            if inView(point, 8) then
                local marker = layer:get("staff" .. name, function()
                    local frame = MapMarkers.dot(COLORS.Staff, (options.PlayerSize or 8) + 2)
                    Ui.text(frame, "\u{1F46E}", math.max((options.PlayerSize or 8) - 1, 8), {
                        Size = UDim2.fromScale(1, 1),
                        TextXAlignment = Enum.TextXAlignment.Center,
                        TextWrapped = false,
                        ZIndex = 4,
                    })
                    if options.Names then
                        Ui.text(frame, name, 11, {
                            AnchorPoint = Vector2.new(0.5, 1),
                            Position = UDim2.new(0.5, 0, 0, -2),
                            Size = UDim2.fromOffset(120, 14),
                            Font = Enum.Font.GothamBold,
                            TextColor3 = COLORS.Staff,
                            TextXAlignment = Enum.TextXAlignment.Center,
                            TextStrokeTransparency = 0.3,
                            TextWrapped = false,
                        })
                    end
                    return frame
                end)
                marker.Position = UDim2.fromOffset(point.X, point.Y)
            end
        end
    end

    for _, other in Players:GetPlayers() do
        local otherRoot = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
        if otherRoot then
            local point = renderer:worldToView(otherRoot.Position.X, otherRoot.Position.Z)
            if inView(point, 8) then
                local dot = layer:get("player" .. other.UserId, function()
                    local frame = MapMarkers.dot(COLORS.Player, options.PlayerSize)
                    if options.Names then
                        Ui.text(frame, other.DisplayName, 11, {
                            AnchorPoint = Vector2.new(0.5, 1),
                            Position = UDim2.new(0.5, 0, 0, -2),
                            Size = UDim2.fromOffset(120, 14),
                            Font = Enum.Font.GothamBold,
                            TextXAlignment = Enum.TextXAlignment.Center,
                            TextStrokeTransparency = 0.3,
                            TextWrapped = false,
                        })
                    end
                    return frame
                end)
                dot.Position = UDim2.fromOffset(point.X, point.Y)
            end
        end
    end

    local waypoint = Waypoint.get()
    if waypoint then
        local point = renderer:worldToView(waypoint.X, waypoint.Y)
        if options.ClampWaypoint then
            local margin = 12
            point = Vector2.new(
                math.clamp(point.X, margin, viewSize.X - margin),
                math.clamp(point.Y, margin + 10, viewSize.Y - margin)
            )
        end
        if inView(point, 20) then
            local pin = layer:get("waypoint", function()
                return MapMarkers.pin(options.PinSize)
            end)
            pin.Position = UDim2.fromOffset(point.X, point.Y)
        end
    end

    if root then
        local point = renderer:worldToView(root.Position.X, root.Position.Z)
        if inView(point, 12) then
            local arrow = layer:get("self", function()
                return MapMarkers.arrow(options.ArrowSize)
            end)
            arrow.Position = UDim2.fromOffset(point.X, point.Y)
            arrow.Rotation = headingDegrees(root.CFrame.LookVector)
        end
    end

    layer:finish()
end

return MapMarkers
