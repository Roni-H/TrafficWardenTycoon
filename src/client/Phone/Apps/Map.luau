--!nonstrict
-- Map: the real city map (baked MapData) with you, parked cars, the HQ and the shared
-- waypoint. Drag to move, + / - to zoom, the target button follows you again.
-- Tap a car to select it, tap the map to set a waypoint (tap it again to remove).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent.Parent
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local MapRenderer = require(Client:WaitForChild("Map"):WaitForChild("MapRenderer"))
local MapMarkers = require(Client:WaitForChild("Map"):WaitForChild("MapMarkers"))

local L, K = Locale.get, Locale.token

local App = {
    Id = "Map",
    Name = K("app.Map.name"),
    Icon = "\u{1F5FA}\u{FE0F}",
    Color = Color3.fromRGB(46, 160, 90),
    Title = K("app.Map.title"),
    Badge = { Text = "GPS", Tone = "good" },
}

local ZOOMS = { 0.45, 0.7, 1.05, 1.6, 2.4 } -- pixels per stud
local DRAG_THRESHOLD = 6

function App.build(page, ctx)
    local Ui, State, Waypoint, Anim, Sfx = ctx.Ui, ctx.State, ctx.Waypoint, ctx.Anim, ctx.Sfx
    local T = Ui.Theme
    local player = Players.LocalPlayer

    -- Map (a CanvasGroup so it gets rounded corners).
    local view = Ui.new("CanvasGroup", {
        Name = "MapView",
        Position = UDim2.fromOffset(12, 10),
        Size = UDim2.new(1, -24, 0, 300),
        BorderSizePixel = 0,
        Parent = page,
    })
    Ui.corner(view, 16)
    local input = Ui.new("Frame", {
        Name = "Input",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Active = true,
        ZIndex = 4,
        Parent = view,
    })
    local renderer = MapRenderer.new(view)
    local markers = MapMarkers.newLayer(view, 5)

    local function mapButton(text, y)
        local button = Ui.new("TextButton", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -8, 0, y),
            Size = UDim2.fromOffset(32, 32),
            BackgroundColor3 = Color3.fromRGB(20, 22, 28),
            BackgroundTransparency = 0.1,
            Font = Enum.Font.GothamBold,
            Text = text,
            TextSize = 17,
            TextColor3 = T.Text,
            ZIndex = 8,
            Parent = view,
        })
        Ui.corner(button, 10)
        Ui.stroke(button, Color3.fromRGB(70, 74, 86), 1)
        return button
    end
    local zoomIn = mapButton("+", 8)
    local zoomOut = mapButton("\u{2212}", 44)
    local followButton = mapButton("\u{25CE}", 88)

    local compass = Ui.text(view, "N \u{2191}", 11, {
        Position = UDim2.fromOffset(10, 8),
        Size = UDim2.fromOffset(40, 14),
        Font = Enum.Font.GothamBlack,
        TextStrokeTransparency = 0.4,
        ZIndex = 8,
    })
    local scaleLabel = Ui.text(view, "", 10, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 10, 1, -8),
        Size = UDim2.fromOffset(90, 14),
        Font = Enum.Font.GothamBold,
        TextStrokeTransparency = 0.4,
        ZIndex = 8,
    })

    -- Info card under the map.
    local info = Ui.card(page, {
        Position = UDim2.fromOffset(12, 320),
        Size = UDim2.new(1, -24, 0, 0),
    })
    local nearestValue = Ui.row(info, K("map.nearest"), "-", { LayoutOrder = 1 })
    local waypointRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 2, Parent = info })
    Ui.text(waypointRow, K("map.waypoint"), 12, { Size = UDim2.new(0.4, 0, 1, 0), TextColor3 = T.SubText })
    local waypointValue = Ui.text(waypointRow, "-", 13, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.new(0.6, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    })
    local clearButton = Ui.badge(waypointRow, K("map.remove"), "bad", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
    })
    local clearHit = Ui.new("TextButton", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Text = "",
        Parent = clearButton,
    })
    local navigate = Ui.button(info, "", nil, {
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 34),
        TextSize = 13,
        BackgroundColor3 = T.BlueBg,
        TextColor3 = T.Blue,
    })
    Ui.text(info, K("map.tap_hint"), 10, {
        LayoutOrder = 4,
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })

    -- State ---------------------------------------------------------------------------
    local zoomIndex = 2
    local follow = true
    local center = Vector2.zero
    local drag = nil

    local function root()
        local character = player.Character
        return character and character:FindFirstChild("HumanoidRootPart")
    end

    local function localPoint(screenPosition)
        local size = renderer:viewSize()
        local absolute = view.AbsoluteSize
        local scale = if absolute.X > 0 then size.X / absolute.X else 1
        return (Vector2.new(screenPosition.X, screenPosition.Y) - view.AbsolutePosition) * scale
    end

    local function selectCar(plate)
        Sfx.play("Select")
        if State.lookup(plate) then
            ctx.notify(K("map.selected", { plate = plate }), "info", App.Name, "\u{1F697}", Color3.fromRGB(46, 160, 90), true)
        else
            ctx.toast(K("phone.car_gone"), "bad")
        end
    end

    local markerOptions = { CarSize = 11, PlayerSize = 9, ArrowSize = 20, PinSize = 24, OnCar = selectCar }

    local function navigateTo(plate)
        local position = plate and MapMarkers.carPosition(plate)
        if not position then
            ctx.toast(K("map.select_first"), "warn")
            return false
        end
        Waypoint.set(Vector2.new(position.X, position.Z))
        ctx.notify(K("map.route_to", { plate = plate }), "info", App.Name, "\u{1F9ED}", Color3.fromRGB(46, 160, 90))
        return true
    end

    zoomIn.Activated:Connect(function()
        zoomIndex = math.min(zoomIndex + 1, #ZOOMS)
    end)
    zoomOut.Activated:Connect(function()
        zoomIndex = math.max(zoomIndex - 1, 1)
    end)
    followButton.Activated:Connect(function()
        follow = true
    end)
    clearHit.Activated:Connect(function()
        Sfx.play("Click")
        Waypoint.set(nil)
    end)
    navigate.Activated:Connect(function()
        navigateTo(State.Record and State.Record.Plate)
    end)

    input.InputBegan:Connect(function(object)
        if object.UserInputType == Enum.UserInputType.MouseButton1 or object.UserInputType == Enum.UserInputType.Touch then
            drag = { Start = Vector2.new(object.Position.X, object.Position.Y), Center = center, Moved = false }
        end
    end)
    UserInputService.InputChanged:Connect(function(object)
        if drag and (object.UserInputType == Enum.UserInputType.MouseMovement or object.UserInputType == Enum.UserInputType.Touch) then
            local now = Vector2.new(object.Position.X, object.Position.Y)
            local deltaLocal = localPoint(now) - localPoint(drag.Start)
            if deltaLocal.Magnitude > DRAG_THRESHOLD then
                drag.Moved = true
                follow = false
            end
            if drag.Moved then
                center = drag.Center - deltaLocal / ZOOMS[zoomIndex]
            end
        end
    end)
    UserInputService.InputEnded:Connect(function(object)
        if not drag or not (object.UserInputType == Enum.UserInputType.MouseButton1 or object.UserInputType == Enum.UserInputType.Touch) then
            return
        end
        local finished = drag
        drag = nil
        if finished.Moved or not page.Visible then
            return
        end
        local point = localPoint(Vector2.new(object.Position.X, object.Position.Y))
        local waypoint = Waypoint.get()
        if waypoint and (renderer:worldToView(waypoint.X, waypoint.Y) - point).Magnitude < 16 then
            Sfx.play("Click")
            Waypoint.set(nil)
            return
        end
        Sfx.play("Select")
        Waypoint.set(renderer:viewToWorld(point.X, point.Y))
    end)

    -- Frame loop while the app is visible.
    local connection = nil
    local lastInfo = 0
    local function step()
        if not page.Visible or not ctx.isOpen() then
            connection:Disconnect()
            connection = nil
            return
        end
        local rootPart = root()
        if follow and rootPart then
            center = Vector2.new(rootPart.Position.X, rootPart.Position.Z)
        end
        local zoom = ZOOMS[zoomIndex]
        renderer:setView(center.X, center.Y, zoom)
        markerOptions.SelectedPlate = State.Record and State.Record.Plate
        MapMarkers.update(renderer, markers, markerOptions)
        followButton.TextColor3 = if follow then T.Blue else T.Text

        if os.clock() - lastInfo > 0.25 and rootPart then
            lastInfo = os.clock()
            local metres = 50
            for _, candidate in { 25, 50, 100, 200, 250, 500 } do
                if candidate * zoom >= 50 then
                    metres = candidate
                    break
                end
            end
            scaleLabel.Text = "\u{2014} " .. metres .. " m"

            -- Nearest waiting car.
            local nearestPlate, nearestDistance = nil, math.huge
            local folder = workspace:FindFirstChild("Violations")
            for _, car in (folder and folder:GetChildren() or {}) do
                local plate = car:GetAttribute("Plate")
                if plate and car.PrimaryPart and not car:GetAttribute("Ticketed") then
                    local distance = (car.PrimaryPart.Position - rootPart.Position).Magnitude
                    if distance < nearestDistance then
                        nearestPlate, nearestDistance = plate, distance
                    end
                end
            end
            nearestValue.Text = if nearestPlate then string.format("%s \u{b7} %d m", nearestPlate, nearestDistance) else "-"

            local waypoint = Waypoint.get()
            clearButton.Visible = waypoint ~= nil
            waypointValue.Position = UDim2.new(1, if waypoint then -62 else 0, 0, 0)
            waypointValue.Text = if waypoint
                then math.floor((Vector2.new(rootPart.Position.X, rootPart.Position.Z) - waypoint).Magnitude) .. " m"
                else L("map.not_set")
            navigate.Text = "\u{1F9ED}  " .. (if State.Record then L("map.navigate_to", { plate = State.Record.Plate }) else L("map.navigate_selected"))
        end
    end

    ctx.navigateToCar = navigateTo

    return {
        onShow = function(args)
            if args and args.navigate then
                navigateTo(args.navigate)
            end
            follow = true
            if not connection then
                connection = RunService.RenderStepped:Connect(step)
            end
        end,
    }
end

return App
