--!nonstrict
--[[
    MapController - minimap in the corner of the HUD and the big city map (M key).

    Both draw the baked city from Shared.MapData through MapRenderer (re-bake with
    ServerStorage.Tools.MapBaker after editing the map) and put live markers on top:
      you (arrow), other players, illegally parked cars (Workspace.Violations), the
      company HQ (parts tagged Config.Company.ComputerTag), place names and a waypoint.

    Big map: drag to move, mouse wheel / + - to zoom, click to set a waypoint (click it
    again to remove). The waypoint also shows in the world and on the minimap.
    Minimap: bottom-left with a keyboard, top-right under the round top buttons on touch
    devices; click it to open the big map. Phones (the compact phone HUD, UiBus "HudPhone", or
    a touch screen under COMPACT_HEIGHT tall) get no minimap at all; the top bar's "..." menu
    has MAP instead.
    UiBus state "MinimapBottom" = where the touch minimap ends (0 when there is none), so the
    HUD's side buttons start below it.
    While the player drives (UiBus "Driving", VehicleController) the minimap grows into a
    wide driving map and zooms out to show more of the streets ahead; getting out shrinks it
    back to the normal minimap.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local ClientFolder = script.Parent.Parent
local Ui = require(ClientFolder:WaitForChild("Phone"):WaitForChild("Ui"))
local MapRenderer = require(ClientFolder:WaitForChild("Map"):WaitForChild("MapRenderer"))
local MapMarkers = require(ClientFolder:WaitForChild("Map"):WaitForChild("MapMarkers"))
local Util = ClientFolder:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Settings = require(Util:WaitForChild("Settings"))
local Sfx = require(Util:WaitForChild("Sfx"))
local Waypoint = require(Util:WaitForChild("Waypoint"))
local UiBus = require(Util:WaitForChild("UiBus"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))
local Graphics = require(Util:WaitForChild("Graphics"))

-- On a phone / Performance graphics the minimap redraws at most this often (the big map
-- and other devices every frame): ~90 car markers each frame is real work on a phone.
local MINIMAP_LIGHT_HZ = 30

local L, K = Locale.get, Locale.token
local TOGGLE_KEY = Enum.KeyCode.M
local MINIMAP_SIZE = 210 -- pixels at 1080p, scaled with the screen
local COMPACT_HEIGHT = 500 -- shorter touch screens (phones) have no minimap; see HudController
local MINIMAP_ZOOMS = { 1.1, 0.75, 0.45 } -- pixels per stud for the MinimapZoom setting
local DRIVE_WIDTH, DRIVE_HEIGHT = 2.1, 1.6 -- driving map size, times the minimap size
local DRIVE_TOUCH = 1.3 -- the same on touch screens (square: it sits under the top buttons)
local DRIVE_ZOOM = 0.6 -- zoom while driving, times the MinimapZoom setting
local RESIZE_SECONDS = 0.35
local BIG_MAP_DETAIL_FROM = 0.9 -- pixels per stud where the big map switches to full detail
local BIG_MAP_MAX_ZOOM = 4
local BIG_MAP_OPEN_ZOOM = 1
local DRAG_THRESHOLD = 6
local WAYPOINT_REACHED = 14

local COLORS = MapMarkers.Colors

local MapController = {}

function MapController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local mapFolder = Workspace:FindFirstChild("Map")
    local streetY = mapFolder and mapFolder:GetAttribute("StreetY") or 282

    local waypointPart = nil
    local bigMapOpen = false

    -- Minimap -------------------------------------------------------------------------
    local hud = Ui.new("ScreenGui", {
        Name = "Minimap",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 3,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local minimap = Ui.new("Frame", {
        Name = "Frame",
        BackgroundColor3 = Color3.fromRGB(16, 18, 24),
        BorderSizePixel = 0,
        Parent = hud,
    })
    Ui.corner(minimap, 18)
    Ui.stroke(minimap, Color3.fromRGB(70, 76, 92), 2)
    -- CanvasGroup so the map is clipped to the rounded corners.
    local miniView = Ui.new("CanvasGroup", {
        Name = "View",
        Position = UDim2.fromOffset(5, 5),
        Size = UDim2.new(1, -10, 1, -10),
        BorderSizePixel = 0,
        Parent = minimap,
    })
    Ui.corner(miniView, 14)
    local miniRenderer = MapRenderer.new(miniView)
    local miniMarkers = MapMarkers.newLayer(miniView, 5)
    local north = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 3),
        Size = UDim2.fromOffset(20, 20),
        BackgroundColor3 = Color3.fromRGB(16, 18, 24),
        Font = Enum.Font.GothamBlack,
        Text = "N",
        TextSize = 11,
        TextColor3 = Color3.new(1, 1, 1),
        ZIndex = 6,
        Parent = minimap,
    })
    Ui.corner(north, 10)
    Ui.stroke(north, Color3.fromRGB(70, 76, 92), 1.5)
    local miniInfo = Ui.text(minimap, "", 11, {
        Position = UDim2.new(0, 0, 1, 6),
        Size = UDim2.new(1, 0, 0, 16),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextStrokeTransparency = 0.5,
        TextWrapped = false,
    })
    local miniButton = Ui.new("TextButton", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Text = "",
        ZIndex = 10,
        Parent = minimap,
    })

    local lastSize = nil
    local function layoutMinimap()
        local camera = Workspace.CurrentCamera
        local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
        local size = math.floor(math.clamp(viewport.Y / 1080, 0.65, 1.2) * MINIMAP_SIZE)
        local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
        local driving = UiBus.get("Driving") == true
        local width, height = size, size
        if UiBus.get("HudPhone") == true then
            -- phones (HudController's compact HUD): no minimap at all; the big map is in the
            -- top bar's "..." menu
            minimap.Visible = false
            UiBus.set("MinimapBottom", 0)
            return
        end
        if touch then
            size = math.floor(size * 0.75)
            width, height = size, size
            if driving then
                width = math.floor(size * DRIVE_TOUCH)
                height = width
            end
            local compact = viewport.Y < COMPACT_HEIGHT
            local top = (UiBus.get("TopBarBottom") or 90) + 10
            minimap.Visible = not compact
            minimap.AnchorPoint = Vector2.new(1, 0)
            minimap.Position = UDim2.new(1, -12, 0, top)
            -- + the "M · Map" line under the frame
            UiBus.set("MinimapBottom", if compact then 0 else top + height + 24)
        else
            minimap.Visible = true
            minimap.AnchorPoint = Vector2.new(0, 1)
            minimap.Position = UDim2.new(0, 16, 1, -34)
            UiBus.set("MinimapBottom", 0)
            if driving then
                -- grow up to the bottom of the left HUD stack and right up to the speedometer
                -- (bottom centre, 220 px wide)
                local usable = viewport.Y - GuiService:GetGuiInset().Y
                local maxHeight = usable - 34 - 16 - (UiBus.get("HudLeftBottom") or 0)
                local maxWidth = viewport.X / 2 - 110 - 16 - 24
                width = math.floor(math.clamp(size * DRIVE_WIDTH, size, math.max(size, maxWidth)))
                height = math.floor(math.clamp(size * DRIVE_HEIGHT, size, math.max(size, maxHeight)))
            end
        end
        local goal = UDim2.fromOffset(width, height)
        if lastSize == nil then
            minimap.Size = goal
        elseif goal ~= lastSize then
            Anim.tween(minimap, RESIZE_SECONDS, { Size = goal }, Enum.EasingStyle.Quad)
        end
        lastSize = goal
    end

    -- Big map -------------------------------------------------------------------------
    local bigGui = Ui.new("ScreenGui", {
        Name = "CityMap",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 7,
        IgnoreGuiInset = true,
        Enabled = false,
        Parent = player.PlayerGui,
    })
    Ui.new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
        Active = true,
        Parent = bigGui,
    })
    local panel = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -60, 1, -60),
        BackgroundColor3 = Color3.fromRGB(12, 14, 20),
        BorderSizePixel = 0,
        Parent = bigGui,
    })
    Ui.corner(panel, 16)
    Ui.stroke(panel, Color3.fromRGB(60, 66, 82), 2)
    Ui.new("UISizeConstraint", { MaxSize = Vector2.new(1700, 1000), Parent = panel })

    Ui.text(panel, Locale.format("\u{1F5FA}\u{FE0F}  {text}", { text = K("citymap.title") }), 18, {
        Position = UDim2.fromOffset(20, 12),
        Size = UDim2.new(0, 300, 0, 28),
        Font = Enum.Font.GothamBlack,
        TextWrapped = false,
    })
    Ui.text(panel, K("citymap.help"), 12, {
        Position = UDim2.fromOffset(300, 12),
        Size = UDim2.new(1, -370, 0, 28),
        TextColor3 = T.SubText,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local closeButton = Ui.button(panel, "\u{D7}", nil, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 10),
        Size = UDim2.fromOffset(34, 32),
        TextSize = 18,
    })

    local bigView = Ui.new("Frame", {
        Name = "View",
        Position = UDim2.fromOffset(12, 52),
        Size = UDim2.new(1, -24, 1, -112),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Active = true,
        Parent = panel,
    })
    local bigRenderer = MapRenderer.new(bigView, { DetailMinPixelsPerStud = BIG_MAP_DETAIL_FROM })
    local bigLabels = MapMarkers.newLayer(bigView, 4)
    local bigMarkers = MapMarkers.newLayer(bigView, 5)

    -- Legend (top-left of the map).
    local legend = Ui.new("Frame", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.fromOffset(170, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Color3.fromRGB(14, 16, 22),
        BackgroundTransparency = 0.1,
        BorderSizePixel = 0,
        ZIndex = 8,
        Parent = bigView,
    })
    Ui.corner(legend, 10)
    Ui.stroke(legend)
    Ui.padding(legend, 10)
    Ui.list(legend, 5)
    local palette = MapRenderer.Data.Palette
    local legendRows = {
        { K("citymap.road"), palette[2], "square" },
        { K("citymap.sidewalk"), palette[3], "square" },
        { K("citymap.park"), palette[4], "square" },
        { K("citymap.water"), palette[1], "square" },
        { K("citymap.building"), palette[8], "square" },
        { K("citymap.locked_legend"), Color3.fromRGB(70, 72, 80), "square" },
        { K("citymap.hq"), COLORS.HQ, "square" },
        { K("citymap.you"), COLORS.Self, "arrow" },
        { K("citymap.players"), COLORS.Player, "dot" },
        { K("citymap.staff"), COLORS.Staff, "dot" },
        { K("citymap.car"), COLORS.Car, "dot" },
        { K("map.waypoint"), COLORS.Waypoint, "pin" },
    }
    for index, row in legendRows do
        local line = Ui.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 16),
            LayoutOrder = index,
            ZIndex = 8,
            Parent = legend,
        })
        local swatch
        if row[3] == "arrow" then
            swatch = Ui.text(line, "\u{25B2}", 13, { Size = UDim2.fromOffset(16, 16), TextColor3 = row[2], TextXAlignment = Enum.TextXAlignment.Center })
        elseif row[3] == "pin" then
            swatch = Ui.text(line, "\u{1F4CD}", 12, { Size = UDim2.fromOffset(16, 16), TextXAlignment = Enum.TextXAlignment.Center })
        else
            swatch = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 2, 0.5, 0),
                Size = UDim2.fromOffset(12, 12),
                BackgroundColor3 = row[2],
                BorderSizePixel = 0,
                Parent = line,
            })
            Ui.stroke(swatch, Color3.fromRGB(120, 126, 140), 1)
            if row[3] == "dot" then
                Ui.corner(swatch, 6)
            else
                Ui.corner(swatch, 3)
            end
        end
        swatch.ZIndex = 8
        Ui.fit(Ui.text(line, row[1], 11, {
            Position = UDim2.fromOffset(22, 0),
            Size = UDim2.new(1, -22, 1, 0),
            TextColor3 = T.SubText,
            TextWrapped = false,
            ZIndex = 8,
        }))
    end

    -- Footer: scale bar + buttons.
    local scaleBar = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 20, 1, -30),
        Size = UDim2.fromOffset(100, 4),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = panel,
    })
    local scaleLabel = Ui.text(panel, "", 12, {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 130, 1, -30),
        Size = UDim2.fromOffset(200, 20),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
    })
    local buttonRow = Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 1, -30),
        Size = UDim2.fromOffset(600, 36),
        BackgroundTransparency = 1,
        Parent = panel,
    })
    Ui.list(buttonRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    local function footerButton(text, order, width)
        return Ui.button(buttonRow, text, nil, {
            Size = UDim2.fromOffset(width, 36),
            TextSize = 14,
            LayoutOrder = order,
        })
    end
    local clearButton = footerButton(Locale.format("\u{D7}  {text}", { text = K("citymap.remove_waypoint") }), 1, 170)
    local centerButton = footerButton(K("citymap.center"), 2, 140)
    local zoomOutButton = footerButton("\u{2212}", 3, 40)
    local zoomInButton = footerButton("+", 4, 40)

    -- Waypoint (shared state in Util.Waypoint; the phone map can set it too) -----------
    local waypointPart = nil
    local function onWaypointChanged(position)
        if waypointPart then
            waypointPart:Destroy()
            waypointPart = nil
        end
        clearButton.Visible = position ~= nil
        if not position then
            return
        end
        -- A local marker in the world (only this player sees it).
        local part = Instance.new("Part")
        part.Name = "MapWaypoint"
        part.Anchored = true
        part.CanCollide = false
        part.CanQuery = false
        part.CanTouch = false
        part.Transparency = 1
        part.Size = Vector3.one
        part.Position = Vector3.new(position.X, streetY + 2, position.Y)
        local billboard = Instance.new("BillboardGui")
        billboard.AlwaysOnTop = true
        billboard.Size = UDim2.fromOffset(120, 54)
        billboard.StudsOffset = Vector3.new(0, 6, 0)
        billboard.LightInfluence = 0
        billboard.Parent = part
        Ui.text(billboard, "\u{1F4CD}", 28, { Size = UDim2.new(1, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Center })
        Ui.text(billboard, "", 13, {
            Name = "Distance",
            Position = UDim2.fromOffset(0, 32),
            Size = UDim2.new(1, 0, 0, 18),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextStrokeTransparency = 0.3,
        })
        part.Parent = Workspace
        waypointPart = part
    end
    Waypoint.Changed:Connect(onWaypointChanged)
    clearButton.Visible = false

    local function setWaypoint(position)
        Sfx.play(if position then "Select" else "Click")
        Waypoint.set(position)
    end

    local MINI_OPTIONS = { CarSize = 8, PlayerSize = 8, ArrowSize = 18, PinSize = 20, ClampWaypoint = true }
    local BIG_OPTIONS = { CarSize = 10, PlayerSize = 11, ArrowSize = 24, PinSize = 28, Names = true }

    local function updateLabels()
        bigLabels:begin()
        local size = math.clamp(math.floor(bigRenderer.PixelsPerStud * 14), 11, 20)
        for index, entry in MapRenderer.Data.Labels do
            local point = bigRenderer:worldToView(entry.X, entry.Z)
            -- The baked names are English or Finnish; citymap.place.<name> translates them.
            local label = bigLabels:get("label" .. Locale.language() .. "_" .. index, function()
                local key = "citymap.place." .. entry.Text
                return MapMarkers.label(if Locale.has(key) then L(key) else entry.Text, size)
            end)
            label.TextSize = size
            label.Position = UDim2.fromOffset(point.X, point.Y)
        end
        bigLabels:finish()
    end

    -- Big map view state ----------------------------------------------------------------
    local bigCenter = Vector2.new(MapRenderer.Data.Origin.X + MapRenderer.Data.Size.X / 2, MapRenderer.Data.Origin.Y + MapRenderer.Data.Size.Y / 2)
    local bigZoom = BIG_MAP_OPEN_ZOOM

    local function minZoom()
        return bigRenderer:fitPixelsPerStud() * 0.9
    end

    -- Keep the map filling the view: the centre may not move so far that empty space
    -- shows beyond the map's edge (if the whole map fits, it stays centred).
    local function clampCenter()
        local data = MapRenderer.Data
        local viewSize = bigRenderer:viewSize()
        local halfW, halfH = viewSize.X / 2 / bigZoom, viewSize.Y / 2 / bigZoom
        local function axis(value, origin, size, half)
            if size <= half * 2 then
                return origin + size / 2
            end
            return math.clamp(value, origin + half, origin + size - half)
        end
        bigCenter = Vector2.new(
            axis(bigCenter.X, data.Origin.X, data.Size.X, halfW),
            axis(bigCenter.Y, data.Origin.Y, data.Size.Y, halfH)
        )
    end

    local function setZoom(newZoom, anchorPixel)
        newZoom = math.clamp(newZoom, minZoom(), BIG_MAP_MAX_ZOOM)
        if anchorPixel then
            -- Keep the world point under the cursor where it is.
            local before = bigRenderer:viewToWorld(anchorPixel.X, anchorPixel.Y)
            bigZoom = newZoom
            bigRenderer:setView(bigCenter.X, bigCenter.Y, bigZoom)
            local after = bigRenderer:viewToWorld(anchorPixel.X, anchorPixel.Y)
            bigCenter += before - after
        else
            bigZoom = newZoom
        end
        clampCenter()
    end

    local function centerOnPlayer()
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if root then
            bigCenter = Vector2.new(root.Position.X, root.Position.Z)
            clampCenter()
        end
    end

    local function minimapAllowed()
        return Settings.get("Minimap") ~= false
    end

    local function setBigMapOpen(open)
        if open == bigMapOpen then
            return
        end
        bigMapOpen = open
        UiBus.set("MapOpen", open)
        bigGui.Enabled = open
        hud.Enabled = not open and minimapAllowed()
        Sfx.play("Swipe")
        if open then
            bigZoom = math.max(BIG_MAP_OPEN_ZOOM, minZoom())
            centerOnPlayer()
            local scale = Anim.scaleOf(panel)
            scale.Scale = 0.94
            Anim.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
        end
    end

    -- Input -----------------------------------------------------------------------------
    local function pointerPosition(input)
        -- Pixel position on the full screen (the big map ignores the top-bar inset).
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.MouseWheel then
            return UserInputService:GetMouseLocation()
        end
        local inset = GuiService:GetGuiInset()
        return Vector2.new(input.Position.X, input.Position.Y) + inset
    end

    local drag = nil -- { Start, Center, Moved }
    bigView.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            drag = { Start = pointerPosition(input), Center = bigCenter, Moved = false }
        end
    end)
    bigView.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            local pixel = pointerPosition(input) - bigView.AbsolutePosition
            setZoom(bigZoom * (1.18 ^ input.Position.Z), pixel)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = pointerPosition(input) - drag.Start
            if delta.Magnitude > DRAG_THRESHOLD then
                drag.Moved = true
            end
            if drag.Moved then
                bigCenter = drag.Center - delta / bigZoom
                clampCenter()
            end
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not drag or not (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            return
        end
        local finished = drag
        drag = nil
        if finished.Moved or not bigMapOpen then
            return
        end
        -- A click: toggle the waypoint.
        local pixel = pointerPosition(input) - bigView.AbsolutePosition
        local waypoint = Waypoint.get()
        if waypoint then
            local current = bigRenderer:worldToView(waypoint.X, waypoint.Y)
            if (current - pixel).Magnitude < 16 then
                setWaypoint(nil)
                return
            end
        end
        setWaypoint(bigRenderer:viewToWorld(pixel.X, pixel.Y))
    end)

    for _, button in { zoomInButton, zoomOutButton, centerButton, clearButton, closeButton } do
        Anim.press(button)
    end
    zoomInButton.Activated:Connect(function()
        setZoom(bigZoom * 1.4)
    end)
    zoomOutButton.Activated:Connect(function()
        setZoom(bigZoom / 1.4)
    end)
    centerButton.Activated:Connect(centerOnPlayer)
    clearButton.Activated:Connect(function()
        setWaypoint(nil)
    end)
    closeButton.Activated:Connect(function()
        setBigMapOpen(false)
    end)
    miniButton.Activated:Connect(function()
        setBigMapOpen(true)
    end)
    -- The HUD's Map button.
    UiBus.register("ToggleMap", function()
        setBigMapOpen(not bigMapOpen)
    end)
    for _, key in { "ComputerOpen", "TabletOpen", "InspectOpen" } do
        UiBus.observe(key, function(value)
            if value == true then
                setBigMapOpen(false)
            end
        end)
    end
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not gameProcessed and input.KeyCode == TOGGLE_KEY then
            setBigMapOpen(not bigMapOpen)
        end
    end)

    -- Scale bar: a round number of metres (1 stud = 1 m on the map).
    local function updateScaleBar()
        local target = 110 / bigZoom
        local steps = { 10, 25, 50, 100, 200, 250, 500, 1000 }
        local metres = steps[#steps]
        for _, step in steps do
            if step >= target then
                metres = step
                break
            end
        end
        scaleBar.Size = UDim2.fromOffset(math.floor(metres * bigZoom), 4)
        scaleLabel.Text = metres .. " m"
        scaleLabel.Position = UDim2.new(0, 28 + math.floor(metres * bigZoom), 1, -30)
    end

    -- Frame loop --------------------------------------------------------------------------
    local lastInfo = 0
    local miniZoom = nil -- eased towards the setting (x DRIVE_ZOOM while driving)
    local miniAt = 0 -- os.clock() of the last minimap redraw
    local lightMode = Graphics.light()
    Graphics.Changed:Connect(function()
        lightMode = Graphics.light()
    end)
    RunService.RenderStepped:Connect(FrameBudget.wrap("Map", function(dt)
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local waypoint = Waypoint.get()

        if waypoint and root then
            local distance = (Vector2.new(root.Position.X, root.Position.Z) - waypoint).Magnitude
            if distance < WAYPOINT_REACHED then
                Sfx.play("Success")
                Waypoint.set(nil)
                waypoint = nil
            elseif waypointPart and os.clock() - lastInfo > 0.2 then
                local label = waypointPart:FindFirstChildWhichIsA("BillboardGui"):FindFirstChild("Distance")
                label.Text = math.floor(distance) .. " m"
            end
        end

        if bigMapOpen then
            bigRenderer:setView(bigCenter.X, bigCenter.Y, bigZoom)
            MapMarkers.update(bigRenderer, bigMarkers, BIG_OPTIONS)
            updateLabels()
            updateScaleBar()
        elseif root and hud.Enabled and minimap.Visible and (not lightMode or os.clock() - miniAt >= 1 / MINIMAP_LIGHT_HZ) then
            dt = math.max(os.clock() - miniAt, dt or 0) -- the zoom eases over the time since the last redraw
            miniAt = os.clock()
            local zoom = MINIMAP_ZOOMS[Settings.get("MinimapZoom")] or MINIMAP_ZOOMS[2]
            if UiBus.get("Driving") then
                zoom *= DRIVE_ZOOM
            end
            miniZoom = if miniZoom then miniZoom + (zoom - miniZoom) * (1 - math.exp(-6 * (dt or 0.016))) else zoom
            miniRenderer:setView(root.Position.X, root.Position.Z, miniZoom)
            MapMarkers.update(miniRenderer, miniMarkers, MINI_OPTIONS)
        end

        if os.clock() - lastInfo > 0.2 then
            lastInfo = os.clock()
            if waypoint and root then
                local distance = (Vector2.new(root.Position.X, root.Position.Z) - waypoint).Magnitude
                miniInfo.Text = "\u{1F4CD} " .. math.floor(distance) .. " m  \u{b7}  M " .. L("citymap.key")
            else
                miniInfo.Text = "M  \u{b7}  " .. L("app.Map.name")
            end
        end
    end))

    Settings.Changed:Connect(function(key)
        if key == "Minimap" then
            hud.Enabled = not bigMapOpen and minimapAllowed()
        end
    end)
    hud.Enabled = minimapAllowed()

    layoutMinimap()
    local function watchCamera()
        layoutMinimap()
        if Workspace.CurrentCamera then
            Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutMinimap)
        end
    end
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
    watchCamera()
    UiBus.observe("TopBarBottom", function()
        layoutMinimap()
    end)
    UiBus.observe("Driving", function()
        layoutMinimap()
    end)
    UiBus.observe("HudPhone", function()
        layoutMinimap()
    end)
    UiBus.observe("HudLeftBottom", function()
        if UiBus.get("Driving") then
            layoutMinimap()
        end
    end)
end

return MapController
