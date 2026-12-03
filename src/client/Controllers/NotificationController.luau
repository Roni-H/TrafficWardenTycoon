--!nonstrict
--[[
    NotificationController - the small notification bar at the bottom of the screen. Every
    "small" message goes here: city events starting and ending, complaints, finished quests,
    level-ups, the welcome after the intro, ... (the server's Notify remote, and
    UiBus.call("Notify", token | text, { Icon?, Tone?, Quiet? }) from any controller).

    New messages slide in one after another; when nothing is new the bar slides away and is
    not on screen at all. Tapping a message while it shows opens the last messages. Quick feedback for a button
    press (UiBus "Toast", HudController) comes here too.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token

local BAR_HEIGHT = 44 -- a touch target: tapping the bar opens the history
local BAR_BOTTOM = 12 -- at the bottom edge: Sgt. Max's radio panel sits above it (DialoguePanel)
local BAR_MAX_WIDTH = 560
local PILL_WIDTH = 64
local SHOW_SECONDS = 4
local SHOW_SECONDS_BUSY = 2.2 -- when more messages are waiting
local HISTORY = 8
local TEXT_SIZE = 16
local PHONE_SCALE = 0.75 -- phones: the bar is smaller

-- Icon by the message's text key (prefix match, first hit wins).
local ICONS = {
    { "event.", "\u{1F389}" },
    { "notif.event_ending", "\u{23F3}" },
    { "notify.complaint", "\u{1F4E8}" },
    { "notify.court", "\u{2696}\u{FE0F}" },
    { "notify.daily_report", "\u{1F4CA}" },
    { "notify.vehicle", "\u{1F527}" },
    { "notify.extra_", "\u{1F4B0}" },
    { "notify.unfounded", "\u{26A0}\u{FE0F}" },
    { "quest.", "\u{2705}" },
    { "gear.", "\u{1F693}" },
    { "notif.level", "\u{2B50}" },
    { "welcome.", "\u{1F44B}" },
}

local NotificationController = {}

local function iconFor(message)
    local key = type(message) == "table" and message.Key
    if type(key) == "string" then
        for _, entry in ICONS do
            if string.sub(key, 1, #entry[1]) == entry[1] then
                return entry[2]
            end
        end
    end
    return "\u{1F514}"
end

local function tween(object, seconds, goal, style)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

function NotificationController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "Notifications",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 21,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local holder = Ui.new("Frame", {
        Name = "Holder",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -BAR_BOTTOM),
        Size = UDim2.fromOffset(BAR_MAX_WIDTH, BAR_HEIGHT),
        BackgroundTransparency = 1,
        Parent = gui,
    })
    local scale = Ui.new("UIScale", { Parent = holder })

    -- The bar itself (a button: tap opens the history)
    local bar = Ui.new("TextButton", {
        Name = "Bar",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.fromOffset(PILL_WIDTH, BAR_HEIGHT),
        BackgroundTransparency = 0.04,
        AutoButtonColor = false,
        ClipsDescendants = true,
        Text = "",
        Visible = false, -- only while a message shows
        Parent = holder,
    })
    local barStroke, barSurface = Kit.surface(bar, T.Accent, BAR_HEIGHT / 2, 0.72)
    local bell = Ui.text(bar, "\u{1F514}", 20, {
        Name = "Icon",
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.fromOffset(26, BAR_HEIGHT),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local count = Ui.text(bar, "", 11, {
        Name = "Count",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(44, BAR_HEIGHT / 2),
        Size = UDim2.fromOffset(20, 18),
        BackgroundColor3 = T.Red,
        BackgroundTransparency = 0,
        Font = Enum.Font.GothamBlack,
        TextColor3 = Color3.new(1, 1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        Visible = false,
    })
    Ui.corner(count, 9)
    local message = Ui.text(bar, "", TEXT_SIZE, {
        Name = "Message",
        Position = UDim2.fromOffset(46, 0),
        Size = UDim2.new(1, -62, 1, 0),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextTransparency = 1,
    })
    -- The time bar runs inside the pill's straight part: ClipsDescendants does not follow
    -- the rounded corners, so a full-width bar would stick out past the curves.
    local track = Ui.new("Frame", {
        Name = "ProgressTrack",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -4),
        Size = UDim2.new(1, -BAR_HEIGHT, 0, 3),
        BackgroundTransparency = 1,
        Parent = bar,
    })
    local progress = Ui.new("Frame", {
        Name = "Progress",
        Size = UDim2.fromScale(0, 1),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        Parent = track,
    })
    Ui.corner(progress, 2)

    -- History panel above the bar
    local panel = Ui.new("Frame", {
        Name = "History",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 0, -8),
        Size = UDim2.fromOffset(BAR_MAX_WIDTH, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 0.03,
        Visible = false,
        Parent = holder,
    })
    Kit.surface(panel, T.Accent, 16, 0.86)
    Ui.padding(panel, 12, 16)
    Ui.list(panel, 6)
    local panelTitle = Ui.text(panel, K("notif.title"), 15, {
        Size = UDim2.new(1, 0, 0, 20),
        Font = Kit.Font.Display,
        TextColor3 = T.Accent,
        TextWrapped = false,
        LayoutOrder = 0,
    })
    _ = panelTitle
    local emptyLabel = Ui.text(panel, K("notif.empty"), 14, {
        Size = UDim2.new(1, 0, 0, 20),
        TextColor3 = Kit.Ink.Caption,
        TextWrapped = false,
        LayoutOrder = 1,
    })

    local history = {} -- newest first: { Message, Icon, At }
    local queue = {}
    local unread = 0
    local showing = false
    local expanded = false
    local rows = {}

    local function viewportWidth()
        local camera = Workspace.CurrentCamera
        return camera and camera.ViewportSize.X or 1280
    end

    local function fit()
        -- phones (the compact HUD): smaller, the middle of the screen is the game
        local phone = UiBus.get("HudPhone") == true
        scale.Scale = if phone then PHONE_SCALE else math.clamp((viewportWidth() - 24) / BAR_MAX_WIDTH, 0.85, 1)
    end
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    UiBus.observe("HudPhone", fit)
    fit()

    local function setUnread(value)
        unread = value
        count.Text = if unread > 9 then "9+" else tostring(unread)
        count.Visible = unread > 0 and not showing
    end

    local function renderHistory()
        for _, row in rows do
            row:Destroy()
        end
        table.clear(rows)
        emptyLabel.Visible = #history == 0
        for index, entry in history do
            local row = Ui.new("Frame", {
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundTransparency = 1,
                LayoutOrder = index + 1,
                Parent = panel,
            })
            Ui.text(row, entry.Icon, 16, { Size = UDim2.fromOffset(24, 26), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
            Ui.text(row, entry.Message, 14, {
                Position = UDim2.fromOffset(30, 0),
                Size = UDim2.new(1, -92, 1, 0),
                TextWrapped = false,
                TextTruncate = Enum.TextTruncate.AtEnd,
            })
            local ago = math.max(os.clock() - entry.At, 0)
            Ui.text(row, if ago < 60 then K("notif.now") else K("notif.minutes", { n = math.floor(ago / 60) }), 13, {
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, 0),
                Size = UDim2.fromOffset(58, 26),
                TextColor3 = Kit.Ink.Caption,
                TextXAlignment = Enum.TextXAlignment.Right,
                TextWrapped = false,
            })
            table.insert(rows, row)
        end
    end

    local function collapse()
        tween(message, 0.15, { TextTransparency = 1 })
        tween(bar, 0.3, { Size = UDim2.fromOffset(PILL_WIDTH, BAR_HEIGHT), Position = UDim2.new(0.5, 0, 1, BAR_HEIGHT + 16) })
        bell.Text = "\u{1F514}"
        barStroke.Color = T.Accent:Lerp(T.Card, 0.5)
        barSurface.Color = Kit.surfaceColors(T.Accent, 0.72)
        progress.Size = UDim2.fromScale(0, 1)
        count.Visible = false
        task.delay(0.3, function()
            if not showing then
                bar.Visible = false
                expanded = false
                panel.Visible = false
            end
        end)
    end

    local function showNext()
        local entry = table.remove(queue, 1)
        if not entry then
            showing = false
            collapse()
            return
        end
        showing = true
        bar.Visible = true
        count.Visible = false
        local text = Locale.resolve(entry.Message)
        local textWidth = math.ceil(TextService:GetTextSize(text, TEXT_SIZE, Enum.Font.GothamBold, Vector2.new(4000, BAR_HEIGHT)).X)
        local width = math.clamp(46 + textWidth + 22, PILL_WIDTH, BAR_MAX_WIDTH)
        bell.Text = entry.Icon
        Locale.bind(message, "Text", entry.Message)
        message.TextTransparency = 1
        local fg = if entry.Tone then Ui.tone(entry.Tone) else T.Accent
        barStroke.Color = fg:Lerp(T.Card, 0.35)
        barSurface.Color = Kit.surfaceColors(fg, 0.72)
        progress.BackgroundColor3 = fg
        bar.Position = UDim2.new(0.5, 0, 1, 8)
        tween(bar, 0.35, { Size = UDim2.fromOffset(width, BAR_HEIGHT), Position = UDim2.new(0.5, 0, 1, 0) }, Enum.EasingStyle.Back)
        task.delay(0.12, function()
            tween(message, 0.2, { TextTransparency = 0 })
        end)
        if not entry.Quiet then
            Sfx.play("Notify")
        end
        local seconds = if #queue > 0 then SHOW_SECONDS_BUSY else SHOW_SECONDS
        progress.Size = UDim2.fromScale(1, 1)
        tween(progress, seconds, { Size = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Linear)
        task.delay(seconds, function()
            tween(message, 0.15, { TextTransparency = 1 })
            task.wait(0.15)
            showNext()
        end)
    end

    local function notify(value, options)
        local text = Locale.resolve(value)
        if type(text) ~= "string" or text == "" then
            return
        end
        options = options or {}
        -- the same message right again: don't stack it
        local last = queue[#queue] or history[1]
        if last and Locale.resolve(last.Message) == text and os.clock() - last.At < 3 then
            return
        end
        local entry = { Message = value, Icon = options.Icon or iconFor(value), Tone = options.Tone, Quiet = options.Quiet, At = os.clock() }
        table.insert(history, 1, entry)
        while #history > HISTORY do
            table.remove(history)
        end
        if expanded then
            renderHistory()
        else
            setUnread(unread + 1)
        end
        table.insert(queue, entry)
        if not showing then
            showNext()
        end
    end

    bar.Activated:Connect(function()
        expanded = not expanded
        panel.Visible = expanded
        Sfx.play("Click")
        if expanded then
            setUnread(0)
            renderHistory()
        end
    end)

    -- the inspect panel sits at the bottom too: step aside while it is open
    UiBus.observe("InspectOpen", function(open)
        holder.Visible = open ~= true
    end)

    UiBus.register("Notify", notify)
    Remotes.get("Notify").OnClientEvent:Connect(function(value)
        if Locale.isToken(value) or type(value) == "string" then
            notify(value)
        end
    end)
    -- (a level-up has its own toast above the minimap, HudController: no second one here)
end

return NotificationController
