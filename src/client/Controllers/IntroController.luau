--!nonstrict
--[[
    IntroController - the ~13 second opening on the first visit only, then the welcome.

    A fast camera ride with big slammed-in titles tells the story and the game:
      1 aerial over the city      "PARKING CHAOS!"
      2 along parked cars         "NOTHING IS SAFE!" + ILLEGAL! stamp
      3 the player's character    "TRAFFIC WARDEN - {name}, that's YOU!"
      4 around a car              Inspect -> Spot the violation -> Ticket it! (+$)
      5 up over the office        Earn cash -> Hire wardens -> Grow your office
      6 title card                TRAFFIC WARDEN TYCOON
    Holding Space (or the skip button on touch, A on a gamepad) skips it at any moment.

    While it plays every other ScreenGui is hidden and the character can't move; both come
    back at the end. Then a big "Welcome, {name}!" (first visit, ClientState Visit.New) or
    "Welcome back, {name}!" shows, and the same text goes to the notification bar.
    UiBus state "IntroPlaying" is true while it runs.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

-- In the canonical office position (HQCatalog.Origin); the intro moves them onto the
-- player's own plot in the HQ Park with PlotLayout.myToWorld.
local HQ_CENTRE = Vector3.new(1245, 290, -1430)
local LOT_CARS = Vector3.new(1311, 286, -1450) -- the parking lot next to the office
local PLOT_WAIT = 5 -- seconds to wait for the server to hand out the plot
local YELLOW = Color3.fromRGB(255, 214, 60)
local RED = Color3.fromRGB(255, 70, 70)
local GREEN = Color3.fromRGB(80, 230, 120)
local TITLE_FONT = Enum.Font.FredokaOne

local IntroController = {}

local function tween(object, seconds, goal, style, direction)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

local function label(parent, size, props)
    local text = Ui.text(parent, "", size, {
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBlack,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeTransparency = 0.25,
        TextStrokeColor3 = Color3.fromRGB(10, 12, 20),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        TextTransparency = 1,
        Size = UDim2.new(1, 0, 0, size + 8),
    })
    for key, value in props or {} do
        text[key] = value
    end
    Ui.new("UIScale", { Parent = text })
    return text
end

-- Cars to film: the ticket cars near the player, else any parked map cars.
local function carsNear(position)
    local list = {}
    local folder = Workspace:FindFirstChild("Violations")
    for _, car in if folder then folder:GetChildren() else {} do
        if car:IsA("Model") and car.PrimaryPart then
            table.insert(list, car)
        end
    end
    if #list == 0 then
        local map = Workspace:FindFirstChild("Map")
        local systems = map and map:FindFirstChild("Systems")
        local parked = systems and systems:FindFirstChild("DrivableCars")
        for _, car in if parked then parked:GetChildren() else {} do
            if car:IsA("Model") then
                table.insert(list, car)
            end
        end
    end
    table.sort(list, function(a, b)
        return (a:GetPivot().Position - position).Magnitude < (b:GetPivot().Position - position).Magnitude
    end)
    return list
end

-- The cinematic plays only on the player's very first visit (ClientState Visit.New, from
-- the save): a returning player goes straight to "Welcome back". IntroPlaying is set at
-- once so the daily reward / starter pack wait until we know which one it is.
function IntroController.start()
    UiBus.set("IntroPlaying", true)
    task.spawn(function()
        local visit = ClientState.get("Visit")
        local waited = 0
        while not visit and waited < 8 do
            waited += task.wait(0.2)
            visit = ClientState.get("Visit")
        end
        if visit and visit.New == true then
            IntroController.play()
        else
            UiBus.set("IntroPlaying", false)
            IntroController.welcome()
        end
    end)
end

function IntroController.play()
    local player = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")
    local camera = Workspace.CurrentCamera
    local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

    UiBus.set("IntroPlaying", true)

    -- Screen ----------------------------------------------------------------------------
    local gui = Ui.new("ScreenGui", {
        Name = "Intro",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 200,
        Parent = playerGui,
    })
    local root = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui })
    -- black first, so the default camera never flashes
    local cover = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 50, Parent = root })
    local dim = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 10, 18), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1, Parent = root })
    local vignette = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 1, Parent = root })
    Ui.new("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.3, 1), NumberSequenceKeypoint.new(0.7, 1), NumberSequenceKeypoint.new(1, 0.2),
        }),
        Parent = vignette,
    })
    local barTop = Ui.new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, -0.11), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 40, Parent = root })
    local barBottom = Ui.new("Frame", { AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, 1.11), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 40, Parent = root })
    local flash = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 45, Parent = root })

    local textBox = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.42),
        Size = UDim2.fromOffset(1000, 260),
        BackgroundTransparency = 1,
        ZIndex = 10,
        Parent = root,
    })
    local boxScale = Ui.new("UIScale", { Parent = textBox })
    local kicker = label(textBox, 26, { Position = UDim2.fromOffset(0, 10), TextColor3 = YELLOW, ZIndex = 11 })
    local title = label(textBox, 84, { Position = UDim2.fromOffset(0, 46), Font = TITLE_FONT, ZIndex = 11 })
    local sub = label(textBox, 28, { Position = UDim2.fromOffset(0, 150), Font = Enum.Font.GothamBold, ZIndex = 11 })
    local stamp = label(root, 96, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.68, 0.68),
        Size = UDim2.fromOffset(520, 110),
        Font = TITLE_FONT,
        TextColor3 = RED,
        TextStrokeColor3 = Color3.new(1, 1, 1),
        TextStrokeTransparency = 0,
        Rotation = -12,
        ZIndex = 12,
    })
    local stampScale = stamp:FindFirstChildOfClass("UIScale")

    -- a row of three steps (how to play / the empire)
    local steps = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 160),
        Size = UDim2.fromOffset(1000, 80),
        BackgroundTransparency = 1,
        ZIndex = 10,
        Parent = textBox,
    })
    local stepList = Ui.list(steps, 18, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center)
    stepList.VerticalAlignment = Enum.VerticalAlignment.Center
    local pills = {}
    for index = 1, 3 do
        local pill = Ui.new("CanvasGroup", {
            Size = UDim2.fromOffset(290, 70),
            BackgroundColor3 = Color3.fromRGB(20, 24, 34),
            BackgroundTransparency = 0.1,
            GroupTransparency = 1,
            LayoutOrder = index,
            ZIndex = 10,
            Parent = steps,
        })
        Ui.corner(pill, 35)
        -- a stroke is drawn outside the CanvasGroup, so it fades on its own
        local stroke = Ui.stroke(pill, YELLOW, 2.5)
        stroke.Transparency = 1
        local icon = Ui.text(pill, "", 34, { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(50, 70), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        local text = Ui.text(pill, "", 24, { Position = UDim2.fromOffset(68, 0), Size = UDim2.new(1, -80, 1, 0), Font = Enum.Font.GothamBlack, TextWrapped = false })
        Ui.fit(text)
        local scale = Ui.new("UIScale", { Parent = pill })
        pills[index] = { Frame = pill, Icon = icon, Text = text, Scale = scale, Stroke = stroke }
    end
    local cash = label(root, 64, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.74),
        Size = UDim2.fromOffset(400, 72),
        Font = TITLE_FONT,
        TextColor3 = GREEN,
        ZIndex = 12,
    })

    -- skip: hold Space / the button
    local skip = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -24, 1, -24),
        Size = UDim2.fromOffset(250, 44),
        BackgroundColor3 = Color3.fromRGB(20, 24, 34),
        BackgroundTransparency = 0.25,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 60,
        Parent = root,
    })
    Ui.corner(skip, 22)
    Ui.stroke(skip, Color3.fromRGB(255, 255, 255), 1).Transparency = 0.6
    local skipFill = Ui.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = YELLOW, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 60, Parent = skip })
    Ui.corner(skipFill, 22)
    Ui.text(skip, K(if touch then "intro.skip_touch" else "intro.skip"), 15, {
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 61,
    })

    local function fit()
        local viewport = camera.ViewportSize
        boxScale.Scale = math.clamp(math.min(viewport.X / 1060, viewport.Y / 620), 0.42, 1.3)
        stamp.Size = UDim2.fromOffset(520 * boxScale.Scale, 110 * boxScale.Scale)
        stamp.TextSize = math.floor(96 * boxScale.Scale)
        cash.TextSize = math.floor(64 * boxScale.Scale)
    end
    fit()
    local fitConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

    -- Hide the rest of the UI and freeze the warden -------------------------------------
    local hidden = {}
    local function hideOthers()
        for _, child in playerGui:GetChildren() do
            if child:IsA("ScreenGui") and child ~= gui and child.Enabled then
                hidden[child] = true
                child.Enabled = false
            end
        end
    end
    hideOthers()
    local hideConnection = RunService.RenderStepped:Connect(hideOthers)

    local controls = nil
    pcall(function()
        local scripts = player:WaitForChild("PlayerScripts", 5)
        local module = scripts and scripts:WaitForChild("PlayerModule", 5)
        controls = module and require(module):GetControls()
        if controls then
            controls:Disable()
        end
    end)

    local character = player.Character or player.CharacterAdded:Wait()
    local rootPart = character:WaitForChild("HumanoidRootPart", 8)
    local oldFov = camera.FieldOfView
    camera.CameraType = Enum.CameraType.Scriptable

    -- Timeline --------------------------------------------------------------------------
    local finished = false
    local cameraTween = nil
    local function shot(fromCF, toCF, seconds, fov)
        if finished then
            return
        end
        if cameraTween then
            cameraTween:Cancel()
        end
        camera.CFrame = fromCF
        camera.FieldOfView = fov or 70
        cameraTween = tween(camera, seconds, { CFrame = toCF }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
    end
    local function doFlash()
        flash.BackgroundTransparency = 0.25
        tween(flash, 0.35, { BackgroundTransparency = 1 })
    end
    local function punch()
        local fov = camera.FieldOfView
        camera.FieldOfView = fov - 6
        tween(camera, 0.35, { FieldOfView = fov }, Enum.EasingStyle.Back)
    end
    local function show(text, value, fromScale, rotation)
        Locale.bind(text, "Text", value or "")
        local scale = text:FindFirstChildOfClass("UIScale")
        text.TextTransparency = 1
        text.TextStrokeTransparency = 1
        scale.Scale = fromScale or 1.8
        text.Rotation = rotation or 0
        tween(text, 0.18, { TextTransparency = 0, TextStrokeTransparency = 0.25 })
        tween(scale, 0.38, { Scale = 1 }, Enum.EasingStyle.Back)
        if rotation then
            tween(text, 0.38, { Rotation = 0 }, Enum.EasingStyle.Back)
        end
    end
    local function hide(text)
        tween(text, 0.15, { TextTransparency = 1, TextStrokeTransparency = 1 })
    end
    local function clearText()
        hide(kicker)
        hide(title)
        hide(sub)
        hide(stamp)
        hide(cash)
        for _, entry in pills do
            tween(entry.Frame, 0.15, { GroupTransparency = 1 })
            tween(entry.Stroke, 0.15, { Transparency = 1 })
        end
    end
    local function say(kickerToken, titleToken, subToken)
        clearText()
        task.delay(0.05, function()
            if finished then
                return
            end
            if kickerToken then
                show(kicker, kickerToken, 1.2)
            end
            if titleToken then
                show(title, titleToken, 2.1, -4)
                Sfx.play("Swipe")
                punch()
            end
            if subToken then
                task.delay(0.25, function()
                    if not finished then
                        show(sub, subToken, 1.1)
                    end
                end)
            end
        end)
    end
    local function pill(index, icon, token, color)
        local entry = pills[index]
        entry.Icon.Text = icon
        Locale.bind(entry.Text, "Text", token)
        entry.Stroke.Color = color or YELLOW
        entry.Scale.Scale = 0.4
        tween(entry.Frame, 0.15, { GroupTransparency = 0 })
        tween(entry.Stroke, 0.15, { Transparency = 0 })
        tween(entry.Scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
        Sfx.playPitched("Click", 1 + index * 0.12)
    end

    -- the shots of the office and its lot follow the player's plot (own, or the party
    -- owner's when working in someone's company)
    -- (worked out in the canonical office space, carried onto the plot with at(), which also
    -- turns them for the second row)
    PlotLayout.waitOwnPlot(PLOT_WAIT)
    local function at(point)
        return PlotLayout.myToWorld(point)
    end
    local hqCentre = HQ_CENTRE
    local lotCars = LOT_CARS

    local here = if rootPart then rootPart.Position else Config.HQ.SpawnPosition
    local cars = carsNear(here)
    local car = cars[1]
    local carPos = if car then car:GetPivot().Position else at(lotCars)
    local heroPos = if rootPart then rootPart.Position else Config.HQ.SpawnPosition
    local heroLook = if rootPart then rootPart.CFrame.LookVector else Vector3.zAxis
    local heroRight = if rootPart then rootPart.CFrame.RightVector else Vector3.xAxis
    heroLook = Vector3.new(heroLook.X, 0, heroLook.Z).Unit

    local function orbit(centre, radius, height, fromAngle, toAngle)
        local a = centre + Vector3.new(math.cos(fromAngle) * radius, height, math.sin(fromAngle) * radius)
        local b = centre + Vector3.new(math.cos(toAngle) * radius, height * 0.8, math.sin(toAngle) * radius)
        return CFrame.lookAt(a, centre), CFrame.lookAt(b, centre)
    end

    local name = player.DisplayName
    local beats = {
        { 0, function()
            shot(CFrame.lookAt(at(hqCentre + Vector3.new(160, 190, -260)), at(hqCentre + Vector3.new(-120, 0, 120))),
                CFrame.lookAt(at(hqCentre + Vector3.new(40, 120, -200)), at(hqCentre + Vector3.new(-60, 0, 80))), 2.5)
            tween(cover, 0.5, { BackgroundTransparency = 1 })
            tween(barTop, 0.5, { Position = UDim2.fromScale(0, 0) })
            tween(barBottom, 0.5, { Position = UDim2.fromScale(0, 1) })
        end },
        { 0.35, function()
            say(nil, K("intro.chaos.title"), K("intro.chaos.sub"))
        end },
        { 2.4, function()
            doFlash()
            -- low pass past an illegally parked car (they have spawned by now), else the lot
            local fresh = carsNear(here)
            local target = fresh[2] or fresh[1]
            if target then
                local cf = target:GetPivot()
                local centre = cf.Position
                local side = cf.RightVector * 9
                shot(CFrame.lookAt(centre + side + cf.LookVector * 16 + Vector3.new(0, 2, 0), centre),
                    CFrame.lookAt(centre + side - cf.LookVector * 10 + Vector3.new(0, 3, 0), centre), 2.3, 62)
            else
                shot(CFrame.lookAt(at(lotCars + Vector3.new(-14, 2, 55)), at(lotCars + Vector3.new(0, 0, 20))),
                    CFrame.lookAt(at(lotCars + Vector3.new(-14, 3, -30)), at(lotCars + Vector3.new(0, 0, -50))), 2.3, 62)
            end
            say(K("intro.unsafe.kicker"), K("intro.unsafe.title"), nil)
        end },
        { 3.3, function()
            show(stamp, K("intro.stamp"), 3, -30)
            Sfx.play("Error")
            punch()
        end },
        { 4.7, function()
            doFlash()
            local eye = heroPos + Vector3.new(0, 1.6, 0)
            shot(CFrame.lookAt(eye + heroLook * 16 + heroRight * 6 + Vector3.new(0, 3, 0), eye),
                CFrame.lookAt(eye + heroLook * 8 + heroRight * 2 + Vector3.new(0, 0.6, 0), eye), 2.1, 55)
            say(K("intro.hero.kicker"), K("intro.hero.title"), K("intro.hero.sub", { name = name }))
        end },
        { 6.8, function()
            doFlash()
            local a, b = orbit(carPos, 18, 7, math.rad(200), math.rad(270))
            shot(a, b, 2.6, 60)
            say(K("intro.how.kicker"), nil, nil)
        end },
        { 7.1, function()
            pill(1, "\u{1F50D}", K("intro.how.inspect"))
        end },
        { 7.55, function()
            pill(2, "\u{1F6A6}", K("intro.how.spot"))
        end },
        { 8.0, function()
            pill(3, "\u{1F9FE}", K("intro.how.ticket"), GREEN)
        end },
        { 8.5, function()
            show(cash, "+" .. "$40", 2.2)
            Sfx.play("Cash")
            tween(cash, 1.1, { Position = UDim2.fromScale(0.5, 0.66) })
        end },
        { 9.4, function()
            doFlash()
            shot(CFrame.lookAt(at(hqCentre + Vector3.new(-50, 10, -70)), at(hqCentre)),
                CFrame.lookAt(at(hqCentre + Vector3.new(-30, 75, -95)), at(hqCentre + Vector3.new(20, 0, 0))), 2.2, 65)
            say(nil, K("intro.empire.title"), nil)
        end },
        { 9.7, function()
            pill(1, "\u{1F4B0}", K("intro.empire.cash"), GREEN)
        end },
        { 10.05, function()
            pill(2, "\u{1F9D1}\u{200D}\u{1F4BC}", K("intro.empire.hire"))
        end },
        { 10.4, function()
            pill(3, "\u{1F3E2}", K("intro.empire.build"))
        end },
        { 11.5, function()
            tween(dim, 0.4, { BackgroundTransparency = 0.35 })
            say("\u{1F17F}\u{FE0F}", K("intro.logo.title"), K("intro.logo.sub"))
            Sfx.play("Success")
        end },
        { 13.2, nil },
    }

    -- Skip and finish -------------------------------------------------------------------
    local holding = false
    local hold = 0
    local function finish()
        if finished then
            return
        end
        finished = true
        if cameraTween then
            cameraTween:Cancel()
        end
        fitConnection:Disconnect()
        doFlash()
        clearText()
        tween(barTop, 0.4, { Position = UDim2.fromScale(0, -0.11) })
        tween(barBottom, 0.4, { Position = UDim2.fromScale(0, 1.11) })
        tween(dim, 0.3, { BackgroundTransparency = 1 })
        tween(vignette, 0.4, { BackgroundTransparency = 1 })
        tween(skip, 0.2, { BackgroundTransparency = 1 })
        skip.Visible = false
        -- glide back behind the warden, then hand the camera back
        local back = rootPart and rootPart.Parent
            and CFrame.lookAt(rootPart.Position - rootPart.CFrame.LookVector * 12 + Vector3.new(0, 5, 0), rootPart.Position + Vector3.new(0, 1.5, 0))
        if back then
            local t = tween(camera, 0.6, { CFrame = back, FieldOfView = oldFov }, Enum.EasingStyle.Quad)
            t.Completed:Wait()
        end
        camera.FieldOfView = oldFov
        camera.CameraType = Enum.CameraType.Custom
        hideConnection:Disconnect()
        for child in hidden do
            if child.Parent then
                child.Enabled = true
            end
        end
        if controls then
            pcall(function()
                controls:Enable()
            end)
        end
        UiBus.set("IntroPlaying", false)
        task.delay(0.3, function()
            gui:Destroy()
        end)
        IntroController.welcome()
    end

    local inputs = {}
    table.insert(inputs, UserInputService.InputBegan:Connect(function(input)
        if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
            holding = true
        end
    end))
    table.insert(inputs, UserInputService.InputEnded:Connect(function(input)
        if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
            holding = false
        end
    end))
    table.insert(inputs, skip.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
            holding = true
        end
    end))
    table.insert(inputs, skip.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
            holding = false
        end
    end))
    local holdSeconds = Config.Intro.SkipHoldSeconds
    local skipConnection
    skipConnection = RunService.Heartbeat:Connect(function(dt)
        if finished then
            skipConnection:Disconnect()
            for _, connection in inputs do
                connection:Disconnect()
            end
            return
        end
        -- IsKeyDown also catches a Space held since before the intro started listening
        local down = holding or UserInputService:IsKeyDown(Enum.KeyCode.Space)
        hold = if down then hold + dt else math.max(hold - dt * 2, 0)
        skipFill.Size = UDim2.fromScale(math.clamp(hold / holdSeconds, 0, 1), 1)
        if hold >= holdSeconds then
            task.spawn(finish)
        end
    end)

    local started = os.clock()
    for _, beat in beats do
        while not finished and os.clock() - started < beat[1] do
            task.wait()
        end
        if finished then
            return
        end
        if beat[2] then
            local ok, err = pcall(beat[2])
            if not ok then
                warn("[Intro] " .. tostring(err))
            end
        end
    end
    finish()
end

-- Big "Welcome (back), {name}!" in the middle of the screen, then into the notification bar.
function IntroController.welcome()
    local player = Players.LocalPlayer
    local visit = ClientState.get("Visit")
    local waited = 0
    while not visit and waited < 6 do
        waited += task.wait(0.2)
        visit = ClientState.get("Visit")
    end
    local new = visit and visit.New == true
    local name = player.DisplayName
    local headline = K(if new then "welcome.new" else "welcome.back", { name = name })
    local subline = if new then K("welcome.new_sub") else K("welcome.back_sub", { level = ClientState.get("Level") or 1 })

    local gui = Ui.new("ScreenGui", {
        Name = "Welcome",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 150,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local card = Ui.new("CanvasGroup", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.36),
        Size = UDim2.fromOffset(720, 150),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        Parent = gui,
    })
    local scale = Ui.new("UIScale", { Scale = 0.6, Parent = card })
    local camera = Workspace.CurrentCamera
    -- on a phone the screen is short: fit the height too
    local viewport = camera.ViewportSize
    local fitScale = math.clamp(math.min(viewport.X / 760, viewport.Y / 420), 0.45, 1.2)
    -- the tutorial card sits in the same spot on small screens: it waits until we are gone
    UiBus.set("WelcomeShowing", true)
    Ui.text(card, "\u{1F44B}", 44, { Size = UDim2.new(1, 0, 0, 50), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    local head = Ui.text(card, headline, 58, {
        Position = UDim2.fromOffset(0, 48),
        Size = UDim2.new(1, 0, 0, 64),
        Font = TITLE_FONT,
        TextColor3 = YELLOW,
        TextStrokeTransparency = 0.2,
        TextStrokeColor3 = Color3.fromRGB(10, 12, 20),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(head)
    local subLabel = Ui.text(card, subline, 20, {
        Position = UDim2.fromOffset(0, 116),
        Size = UDim2.new(1, 0, 0, 28),
        Font = Enum.Font.GothamBold,
        TextStrokeTransparency = 0.3,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(subLabel)
    tween(card, 0.25, { GroupTransparency = 0 })
    tween(scale, 0.5, { Scale = fitScale }, Enum.EasingStyle.Back)
    Sfx.play("Success")
    UiBus.call("Notify", headline, { Icon = "\u{1F44B}", Quiet = true, Tone = "good" })
    task.delay(3.2, function()
        tween(card, 0.4, { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.3) })
        task.wait(0.45)
        gui:Destroy()
        UiBus.set("WelcomeShowing", false)
    end)
end

return IntroController
