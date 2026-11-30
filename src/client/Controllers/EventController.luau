--!nonstrict
--[[
    EventController - banner for the running city event (EventService on the server puts
    it on Workspace attributes): name, area, reward multiplier and time left. Players
    below the event's level see when it opens.
]]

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

local ICONS = { Rush = "\u{1F6A6}", Concert = "\u{1F3B6}" }

local EventController = {}

function EventController.start()
    local bannerY = 150
    local bannerRef = nil
    UiBus.observe("HudLeftBottom", function(bottom)
        if type(bottom) == "number" and bottom > 0 then
            bannerY = bottom + 8
            if bannerRef and bannerRef.Position.X.Offset > 0 then
                bannerRef.Position = UDim2.new(0, 14, 0, bannerY)
            end
        end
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
        Position = UDim2.new(0, 14, 0, bannerY),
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

    local shownId = nil
    local endingTold = nil -- id .. end time of the event we already said is ending
    local function refresh()
        local id = Workspace:GetAttribute("CityEvent") or ""
        local eventType = typesById[id]
        local ends = Workspace:GetAttribute("CityEventEnds") or 0
        local left = ends - Workspace:GetServerTimeNow()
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
            Anim.tween(banner, 0.4, { Position = UDim2.new(0, 14, 0, bannerY) }, Enum.EasingStyle.Back)
            icon.Text = ICONS[id] or "\u{2B50}"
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
