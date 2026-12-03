--!nonstrict
--[[
    LoadingScreen (ReplicatedFirst) - the first thing a player sees, replacing Roblox's
    default loading screen. Deliberately minimal: the game's key art, dimmed a little, with
    the game's name, one thin progress line and a short status in the lower third (the art
    has its characters in the middle). Nothing else moves. The art is preloaded first and
    fades in when it has downloaded; until then the screen is plain dark.

    It stays up until the game has loaded, the character exists and the client controllers
    have started (Main.client sets the player attribute "ClientReady"), and at least
    MIN_SECONDS so it never just flashes. Then it fades out over the intro / the game.
    The ScreenGui carries the attribute "AboveIntro" so IntroController doesn't hide it.

    Texts: ReplicatedFirst runs before ReplicatedStorage has replicated, and Shared.Locale
    caches its tables on first use, so this script must not require Locale early (texts
    from packs still on their way would be missing for the whole session). It reads only
    its own small text pack, always the English one (Shared.locales.en_locale_loading): the
    game starts in English for everyone, and the player's Language setting is not known
    yet this early. Until the pack arrives only the game name shows.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local MIN_SECONDS = 2.5 -- never shorter than this, so it reads as a screen and not a flash
local SKIP_AFTER = 12 -- a quiet skip link appears if loading takes longer than this
local MAX_SECONDS = 45 -- give up waiting and show the game anyway

local BACKGROUND = Color3.fromRGB(12, 13, 16)
local TEXT = Color3.fromRGB(240, 240, 242)
local MUTED = Color3.fromRGB(120, 122, 130)
local TRACK = Color3.fromRGB(38, 40, 46)
local ACCENT = Color3.fromRGB(255, 204, 0) -- warden yellow, the only UI colour on the screen
-- key art (source file: assets-src/loading-background.jpg, 2000x1125)
local BACKGROUND_IMAGE = "rbxassetid://129454068363784"
local IMAGE_DIM = 0.55 -- transparency of the black layer over the art: lower = darker

local function new(className, props)
    local instance = Instance.new(className)
    local parent = props.Parent
    props.Parent = nil
    for key, value in props do
        instance[key] = value
    end
    instance.Parent = parent
    return instance
end

local function tween(object, seconds, goal)
    local t = TweenService:Create(object, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

-- Screen ---------------------------------------------------------------------------------
local gui = new("ScreenGui", {
    Name = "LoadingScreen",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 1000,
    Parent = playerGui,
})
gui:SetAttribute("AboveIntro", true)
-- ours is up, so the default one can go (this order avoids a frame of the bare world)
ReplicatedFirst:RemoveDefaultLoadingScreen()

local root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BACKGROUND, BorderSizePixel = 0, Parent = gui })

-- the art fills the screen (cropped, never stretched), a black layer dims it a little and
-- a dark fade at the bottom keeps the texts readable on any part of the picture
local art = new("ImageLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Image = BACKGROUND_IMAGE,
    ImageTransparency = 1,
    ScaleType = Enum.ScaleType.Crop,
    Parent = root,
})
local dim = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root })
local shade = new("Frame", {
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.fromScale(0, 1),
    Size = UDim2.fromScale(1, 0.5),
    BackgroundColor3 = BACKGROUND,
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    Parent = root,
})
local shadeGradient = new("UIGradient", {
    Rotation = 90,
    Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
    Parent = shade,
})
_ = shadeGradient
local fading = false -- set when the screen starts to go: a late image must not fade in then
local artShownAt = nil -- os.clock() when the art started to fade in
local ART_WAIT = 3 -- wait at most this much past MIN_SECONDS for the art to arrive ...
local ART_SHOW = 1.5 -- ... and then show it at least this long
task.spawn(function()
    -- the fetch status, not art.IsLoaded: IsLoaded only turns true once the image has been
    -- drawn, and at ImageTransparency 1 it never is (so the art never faded in)
    local fetched = false
    -- (the ImageLabel itself: a bare "rbxassetid://" string fetches as the wrong type and fails)
    pcall(ContentProvider.PreloadAsync, ContentProvider, { art }, function(_, status)
        fetched = status == Enum.AssetFetchStatus.Success
    end)
    if art.Parent and fetched and not fading then
        artShownAt = os.clock()
        tween(art, 0.6, { ImageTransparency = 0 })
        tween(dim, 0.6, { BackgroundTransparency = IMAGE_DIM })
        tween(shade, 0.6, { BackgroundTransparency = 0.1 })
    end
end)

local center = new("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.8),
    Size = UDim2.fromOffset(360, 110),
    BackgroundTransparency = 1,
    Parent = root,
})
local scale = new("UIScale", { Parent = center })

local title = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 34),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    Text = "TRAFFIC WARDEN",
    TextSize = 28,
    TextColor3 = TEXT,
    TextTransparency = 1,
    Parent = center,
})
local subtitle = new("TextLabel", {
    Position = UDim2.fromOffset(0, 36),
    Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamMedium,
    Text = "T Y C O O N",
    TextSize = 12,
    TextColor3 = ACCENT,
    TextTransparency = 1,
    Parent = center,
})

local track = new("Frame", {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 76),
    Size = UDim2.new(0.6, 0, 0, 2),
    BackgroundColor3 = TRACK,
    BorderSizePixel = 0,
    Parent = center,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = track })
local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = ACCENT, BorderSizePixel = 0, Parent = track })
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })

local status = new("TextLabel", {
    Position = UDim2.fromOffset(0, 90),
    Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    Text = "",
    TextSize = 12,
    TextColor3 = Color3.fromRGB(175, 177, 186), -- a bit lighter than MUTED: it sits on the art
    Parent = center,
})

local skip = new("TextButton", {
    AnchorPoint = Vector2.new(0.5, 1),
    Position = UDim2.new(0.5, 0, 1, -28),
    Size = UDim2.fromOffset(120, 28),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamMedium,
    Text = "",
    TextSize = 13,
    TextColor3 = MUTED,
    Visible = false,
    Parent = root,
})

-- the name fades in once, everything else is still
tween(title, 0.6, { TextTransparency = 0 })
task.delay(0.15, function()
    tween(subtitle, 0.6, { TextTransparency = 0 })
end)

local function fit()
    local camera = workspace.CurrentCamera
    local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
    scale.Scale = math.clamp(math.min(viewport.X / 900, viewport.Y / 600), 0.8, 1.6)
end
fit()
local fitConnection = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(fit)
local viewportConnection = workspace.CurrentCamera and workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

-- Texts ----------------------------------------------------------------------------------
local texts = nil -- our text pack, once it has replicated
task.spawn(function()
    local shared = ReplicatedStorage:WaitForChild("Shared", 30)
    local folder = shared and shared:WaitForChild("locales", 30)
    local module = folder and folder:WaitForChild("en_locale_loading", 30)
    if module then
        local ok, pack = pcall(require, module)
        if ok and type(pack) == "table" then
            texts = pack
        end
    end
end)
local function text(key)
    return texts and texts[key] or ""
end

-- Progress -------------------------------------------------------------------------------
local startedAt = os.clock()
local progress, shown = 0.02, 0
local stage = "loading.status.assets"
local initialQueue = math.max(ContentProvider.RequestQueueSize, 1)

local stepConnection = RunService.RenderStepped:Connect(function(dt)
    -- the line eases towards the real progress, so it glides instead of jumping
    shown += (progress - shown) * math.min(dt * 5, 1)
    fill.Size = UDim2.fromScale(shown, 1)
    status.Text = text(stage)
    skip.Text = text("loading.skip")
end)

local skipped = false
skip.Activated:Connect(function()
    skipped = true
end)

local function waitUntil(check, low, high)
    while not check() and not skipped and os.clock() - startedAt < MAX_SECONDS do
        if os.clock() - startedAt > SKIP_AFTER then
            skip.Visible = true
        end
        progress = math.max(progress, low + (high - low) * math.clamp(1 - ContentProvider.RequestQueueSize / initialQueue, 0, 1))
        -- creep forward a little so the line never looks stuck
        progress = math.min(progress + 0.0015, high)
        task.wait()
    end
    progress = math.max(progress, high)
end

waitUntil(function()
    return game:IsLoaded()
end, 0.02, 0.6)
stage = "loading.status.city"
waitUntil(function()
    return player.Character ~= nil and player.Character:FindFirstChild("HumanoidRootPart") ~= nil
end, 0.6, 0.8)
stage = "loading.status.warden"
waitUntil(function()
    return player:GetAttribute("ClientReady") == true
end, 0.8, 0.95)
stage = "loading.status.ready"
progress = 1
while os.clock() - startedAt < MIN_SECONDS do
    task.wait()
end
-- the key art is the point of this screen: give it a moment to arrive and be seen
while os.clock() - startedAt < MIN_SECONDS + ART_WAIT and (not artShownAt or os.clock() - artShownAt < ART_SHOW) do
    task.wait()
end
task.wait(0.4) -- let the line reach the end

-- Fade out -------------------------------------------------------------------------------
-- The content fades, then the background fades away over the game (or over the intro,
-- which starts on black anyway).
fading = true
for _, label in { title, subtitle, status, skip } do
    tween(label, 0.3, { TextTransparency = 1 })
end
tween(track, 0.3, { BackgroundTransparency = 1 })
tween(fill, 0.3, { BackgroundTransparency = 1 }).Completed:Wait()
tween(art, 0.5, { ImageTransparency = 1 })
tween(dim, 0.5, { BackgroundTransparency = 1 })
tween(shade, 0.5, { BackgroundTransparency = 1 })
tween(root, 0.5, { BackgroundTransparency = 1 }).Completed:Wait()
stepConnection:Disconnect()
fitConnection:Disconnect()
if viewportConnection then
    viewportConnection:Disconnect()
end
gui:Destroy()
