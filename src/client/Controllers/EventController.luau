--!nonstrict
--[[
    EventController - banner for the running city event (EventService on the server puts
    it on Workspace attributes): name, area, reward multiplier and time left. Players
    below the event's level see when it opens. Phones: a small chip (icon + time left)
    that opens the full banner on a tap.

    The event's hotspot (CityEventCenter) gets a beacon in the world, seen from across the
    city: a pulsing beam of light, a glowing ring over the busy streets (HotspotRadius) and
    no floating name (the HUD's chip names it). Cars drive there (Client/Traffic/TrafficCars).
]]

local TweenService = game:GetService("TweenService")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local UiBus = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("UiBus"))
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))

local K = Locale.token

local BEAM_HEIGHT = 160
local BEACON_COLOR = Color3.fromRGB(255, 204, 0)

-- The beacon over an event's hotspot (drawn on this client only).
local function buildBeacon(center, eventType)
    local folder = Instance.new("Folder")
    folder.Name = "EventBeacon"
    local function part(size, cframe, transparency, shape)
        local p = Instance.new("Part")
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Material = Enum.Material.Neon
        p.Color = BEACON_COLOR
        p.Shape = shape or Enum.PartType.Cylinder
        p.Size = size
        p.CFrame = cframe
        p.Transparency = transparency
        p.Parent = folder
        return p
    end
    local ground = center.Y
    -- the beam: a tall cylinder standing up (a cylinder's axis is its X)
    local beam = part(Vector3.new(BEAM_HEIGHT, 6, 6), CFrame.new(center.X, ground + BEAM_HEIGHT / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)), 0.55)
    TweenService:Create(beam, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.8 }):Play()
    -- the glowing ring: a big see-through surface, costly to draw on a phone - left out there
    local UserInputService = game:GetService("UserInputService")
    if not (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) then
        local radius = Config.Events.HotspotRadius or 110
        local ring = part(Vector3.new(0.2, radius * 2, radius * 2), CFrame.new(center.X, ground + 0.35, center.Z) * CFrame.Angles(0, 0, math.rad(90)), 0.9)
        TweenService:Create(ring, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.96 }):Play()
    end
    -- (no floating name over the beam: it covered the screen; the HUD's chip names the event)
    local _ = eventType
    folder.Parent = Workspace
    return folder
end

local EventController = {}

function EventController.start()
    local bannerY = 150
    local bannerX = 14 -- right of the ride buttons on touch screens (RideController)
    local bannerRef = nil
    local function moveBanner()
        if bannerRef and bannerRef.Position.X.Offset > 0 then
            bannerRef.Position = UDim2.new(0, bannerX, 0, bannerY)
        end
    end
    UiBus.observe("HudLeftBottom", function(bottom)
        if type(bottom) == "number" and bottom > 0 then
            bannerY = bottom + 8
            moveBanner()
        end
    end)
    UiBus.observe("RideBarRight", function(right)
        bannerX = if type(right) == "number" then right + 8 else 14
        moveBanner()
    end)
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local typesById = {}
    for _, eventType in Config.Events.Types do
        typesById[eventType.Id] = eventType
    end

    local gui = Ui.new("ScreenGui", {
        Name = "CityEvent",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 5,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local banner = Ui.new("Frame", {
        Name = "Banner",
        Position = UDim2.new(0, bannerX, 0, bannerY),
        Size = UDim2.fromOffset(250, 62),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Visible = false,
        Parent = gui,
    })
    bannerRef = banner
    Ui.corner(banner, 14)
    local stroke = Ui.stroke(banner, T.Accent, 1.5)
    local gradient = Ui.new("UIGradient", {
        Rotation = 0,
        Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 200, 210)),
        Parent = banner,
    })
    local icon = Ui.text(banner, "", 24, {
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(0, 34, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local title = Ui.text(banner, "", 15, {
        Position = UDim2.fromOffset(50, 7),
        Size = UDim2.new(1, -110, 0, 18),
        Font = Enum.Font.FredokaOne,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local detail = Ui.text(banner, "", 13, {
        Position = UDim2.fromOffset(50, 28),
        Size = UDim2.new(1, -60, 0, 28),
        TextColor3 = Color3.fromRGB(186, 194, 211),
    })
    Ui.fit(detail)
    local timer = Ui.text(banner, "", 14, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 8),
        Size = UDim2.fromOffset(52, 18),
        Font = Enum.Font.FredokaOne,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    })

    -- Phones (UiBus "HudPhone"): only a small chip with the icon and the time left; a tap
    -- opens the full banner for a few seconds (a second tap closes it).
    local CHIP = Vector2.new(52, 50)
    local OPEN_SECONDS = 6
    local tapArea = Ui.new("TextButton", {
        Name = "Open",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 2,
        Parent = banner,
    })
    local expanded, openSerial = false, 0
    local function layout()
        local chip = UiBus.get("HudPhone") == true and not expanded
        banner.Size = if chip then UDim2.fromOffset(CHIP.X, CHIP.Y) else UDim2.fromOffset(250, 62)
        title.Visible = not chip
        detail.Visible = not chip
        tapArea.Visible = UiBus.get("HudPhone") == true
        icon.Position = if chip then UDim2.fromOffset(0, 3) else UDim2.fromOffset(10, 0)
        icon.Size = if chip then UDim2.fromOffset(CHIP.X, 28) else UDim2.new(0, 34, 1, 0)
        icon.TextSize = if chip then 22 else 24
        timer.AnchorPoint = if chip then Vector2.new(0.5, 1) else Vector2.new(1, 0)
        timer.Position = if chip then UDim2.new(0.5, 0, 1, -4) else UDim2.new(1, -10, 0, 8)
        timer.Size = if chip then UDim2.fromOffset(CHIP.X - 6, 16) else UDim2.fromOffset(52, 18)
        timer.TextSize = if chip then 13 else 14
        timer.TextXAlignment = if chip then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right
    end
    tapArea.Activated:Connect(function()
        expanded = not expanded
        openSerial += 1
        local serial = openSerial
        layout()
        Anim.pop(banner)
        if expanded then
            task.delay(OPEN_SECONDS, function()
                if serial == openSerial and expanded then
                    expanded = false
                    layout()
                end
            end)
        end
    end)
    UiBus.observe("HudPhone", function()
        expanded = false
        layout()
    end)

    local shownId = nil
    -- the level-up toast sits in the same spot above the minimap (HudController): while it
    -- shows, the event card slides out to the left and comes back after
    UiBus.observe("LevelToastShowing", function(showing)
        if not banner.Visible or shownId == nil then
            return
        end
        local x = if showing then -270 else bannerX
        Anim.tween(banner, 0.3, { Position = UDim2.new(0, x, 0, bannerY) })
    end)
    local endingTold = nil -- id .. end time of the event we already said is ending
    local beacon, beaconKey = nil, nil
    local function refreshBeacon(eventType, live)
        local center = Workspace:GetAttribute("CityEventCenter")
        local key = if live and eventType and typeof(center) == "Vector3" then eventType.Id .. tostring(center) else nil
        if key == beaconKey then
            return
        end
        if beacon then
            beacon:Destroy()
            beacon = nil
        end
        beaconKey = key
        if key then
            beacon = buildBeacon(center, eventType)
        end
    end
    local function refresh()
        local id = Workspace:GetAttribute("CityEvent") or ""
        local eventType = typesById[id]
        local ends = Workspace:GetAttribute("CityEventEnds") or 0
        local left = ends - Workspace:GetServerTimeNow()
        refreshBeacon(eventType, eventType ~= nil and left > 0)
        if not eventType or left <= 0 then
            if banner.Visible then
                Anim.tween(banner, 0.25, { Position = UDim2.new(0, -270, 0, bannerY) })
                task.delay(0.26, function()
                    if shownId == nil then
                        banner.Visible = false
                    end
                end)
            end
            shownId = nil
            return
        end
        local area = Workspace:GetAttribute("CityEventArea") or ""
        local level = ClientState.get("Level") or 1
        local unlocked = level >= eventType.UnlockLevel
        if shownId ~= id then
            shownId = id
            banner.Visible = true
            banner.Position = UDim2.new(0, -270, 0, bannerY)
            if not UiBus.get("LevelToastShowing") then
                Anim.tween(banner, 0.4, { Position = UDim2.new(0, bannerX, 0, bannerY) }, Enum.EasingStyle.Back)
            end
            icon.Text = eventType.Icon or "\u{2B50}"
            Locale.bind(title, "Text", K("event." .. id .. ".name"))
        end
        if unlocked then
            Locale.bind(detail, "Text", K("event.detail", { area = K("area." .. area), x = eventType.RewardMultiplier }))
            stroke.Color = T.Accent
            banner.BackgroundTransparency = 0
        else
            Locale.bind(detail, "Text", K("event.locked", { level = eventType.UnlockLevel }))
            stroke.Color = T.CardStroke
            banner.BackgroundTransparency = 0.25
        end
        timer.Text = string.format("%d:%02d", left // 60, left % 60)
        gradient.Enabled = unlocked
        -- a heads-up in the notification bar before it ends
        local key = id .. ":" .. tostring(ends)
        if unlocked and left <= 30 and left > 1 and endingTold ~= key then
            endingTold = key
            UiBus.call("Notify", K("notif.event_ending", { name = K("event." .. id .. ".name"), n = math.floor(left) }))
        end
    end

    task.spawn(function()
        while true do
            refresh()
            task.wait(0.5)
        end
    end)
end

return EventController
