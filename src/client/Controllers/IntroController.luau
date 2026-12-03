--!nonstrict
--[[
    IntroController - the opening of a new player's first visit (max 30 s), then the
    welcome. Story: "Your uncle left you this place." (Shared/Onboarding)

      0-5.5 s  (Config.Intro.Long) down on the street by the office: traffic drives past and
               a car near the office comes down the lane and parks in its bay (Arrivals.replay,
               only the picture). "This city has a parking problem." / "Somebody has to fix
               it." Without a parked car by a street nearby this shot is left out.
      next 8 s the situation: a slow camera on the uncle's run-down office (broken sign,
               grimy windows, junk by the door - HQRendererCore draws it while the guide is
               on steps 1-3). One short line: "Your uncle left you this place. Make it the
               best Traffic Warden HQ." It stays only a few seconds.
      then     Sgt. Max, the HQ assistant, greets the new warden (AssistantController's
               "AssistantWelcome" scene: a few lines, Next / Skip, the camera on him and
               then on the first car). The UI stays hidden and the warden still meanwhile.
      then     the camera glides down behind the warden and hands over: the player moves,
               and the guide's arrow (TutorialController) points at the first car.
      10-25 s  the first ticket (guide steps Inspect + Decide: money, sound, rarity reveal).
      25-30 s  the first repair (guide step Repair, RepairController): the toolbox by the
               door buys the new company sign, which shows up at once.

    This controller only plays 0-10 s; the rest is the game itself, led by the guide.
    Holding Space (or the skip button on touch, A on a gamepad) skips the camera part.
    While it plays every other ScreenGui is hidden (except ones with the attribute
    AboveIntro, like the loading screen fading out) and the character can't move.
    UiBus state "IntroPlaying" is true while it runs.

    Returning players (ClientState Visit.New false) get no intro: a big "Welcome back"
    card instead (welcome()).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))
local Onboarding = require(Shared:WaitForChild("Onboarding"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local CharacterLock = require(Util:WaitForChild("CharacterLock"))
local Arrivals = require(Client:WaitForChild("Traffic"):WaitForChild("Arrivals"))

local K = Locale.token

local OFFICE_WAIT = 6 -- seconds to wait for the plot and the drawn office before filming
local YELLOW = Color3.fromRGB(255, 214, 60)
local TITLE_FONT = Enum.Font.FredokaOne
local BAR = 0.11 -- letterbox bar height (share of the screen)

-- The timeline, in seconds from the start (play() adds the street shot in front of the two
-- house shots when the long intro is on and a car can be filmed).
local LONG = Config.Intro.Long == true
local STREET = 6.6 -- the street scene: a car drives in and parks (three quick shots)
local STREET_DRIVE = 4.6 -- ... its drive-in takes this long, then the close-up of it parked
local HOUSE_WIDE = 4.6 -- wide: the whole house from across the street, coming closer
local HOUSE_CLOSE = 3.4 -- close: along the grimy windows to the broken sign
local HANDOVER = 1.5 -- the glide down behind the warden

local IntroController = {}

local function tween(object, seconds, goal, style, direction)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

local function smooth(alpha)
    -- ease in-out (smoothstep): the camera starts and stops softly
    alpha = math.clamp(alpha, 0, 1)
    return alpha * alpha * (3 - 2 * alpha)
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

-- Waits (a little) for the own plot and the office drawn on it, so the camera never films
-- an empty lot.
local function waitForOffice()
    PlotLayout.waitOwnPlot(OFFICE_WAIT)
    local started = os.clock()
    while os.clock() - started < OFFICE_WAIT do
        local hq = Workspace:FindFirstChild("LocalHQ")
        local shell = hq and hq:FindFirstChild("Shell")
        if shell and (shell:FindFirstChild("BrokenSign") or shell:FindFirstChild("Sign")) then
            return
        end
        task.wait(0.1)
    end
end

function IntroController.play()
    local player = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")
    local camera = Workspace.CurrentCamera
    local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

    UiBus.set("IntroPlaying", true)

    -- Screen: black first, letterbox bars, one line of text, the skip button ------------
    local gui = Ui.new("ScreenGui", {
        Name = "Intro",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 200,
        Parent = playerGui,
    })
    -- The black cover and the letterbox bars go edge to edge, also under a phone's notch and
    -- rounded corners (a normal ScreenGui stops at the safe area and leaves the sides open);
    -- the text and the skip button stay in `gui`, inside the safe area.
    local barsGui = Ui.new("ScreenGui", {
        Name = "IntroBars",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ScreenInsets = Enum.ScreenInsets.None,
        DisplayOrder = 199,
        Parent = playerGui,
    })
    barsGui:SetAttribute("AboveIntro", true)
    gui.Destroying:Connect(function()
        barsGui:Destroy()
    end)
    local cover = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 50, Parent = barsGui })
    local barTop = Ui.new("Frame", { Size = UDim2.fromScale(1, BAR), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 10, Parent = barsGui })
    local barBottom = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.fromScale(1, BAR),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 10,
        Parent = barsGui,
    })

    local lineBox = Ui.new("CanvasGroup", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1 - BAR, -18),
        Size = UDim2.fromOffset(760, 96),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        ZIndex = 20,
        Parent = gui,
    })
    local lineScale = Ui.new("UIScale", { Parent = lineBox })
    local story = Ui.text(lineBox, K("intro.uncle.line"), 30, {
        Size = UDim2.new(1, 0, 0, 40),
        Font = TITLE_FONT,
        TextColor3 = Color3.new(1, 1, 1),
        TextStrokeTransparency = 0.4,
        TextStrokeColor3 = Color3.fromRGB(10, 12, 20),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 21,
    })
    Ui.fit(story)
    local goal = Ui.text(lineBox, K("intro.uncle.goal"), 22, {
        Position = UDim2.fromOffset(0, 46),
        Size = UDim2.new(1, 0, 0, 30),
        Font = Enum.Font.GothamBold,
        TextColor3 = YELLOW,
        TextStrokeTransparency = 0.4,
        TextStrokeColor3 = Color3.fromRGB(10, 12, 20),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 21,
    })
    Ui.fit(goal)

    -- skip: hold Space / the button
    local skip = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -20, 1, -14),
        Size = UDim2.fromOffset(190, 40),
        BackgroundColor3 = Color3.fromRGB(20, 22, 30),
        BackgroundTransparency = 0.35,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 30,
        Parent = gui,
    })
    Ui.corner(skip, 20)
    local skipFill = Ui.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = YELLOW, BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 31, Parent = skip })
    Ui.corner(skipFill, 20)
    Ui.text(skip, K(if touch then "intro.skip_touch" else "intro.skip"), 14, {
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.new(1, 1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 32,
    })

    local function fit()
        local viewport = camera.ViewportSize
        lineScale.Scale = math.clamp(math.min((viewport.X - 32) / 760, viewport.Y / 560), 0.45, 1.3)
    end
    fit()
    local fitConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

    -- Hide the rest of the UI and freeze the warden -------------------------------------
    local hidden = {}
    local function hideOthers()
        for _, child in playerGui:GetChildren() do
            -- the loading screen (ReplicatedFirst) fades out by itself over the intro
            if child:IsA("ScreenGui") and child ~= gui and child.Enabled and not child:GetAttribute("AboveIntro") then
                hidden[child] = true
                child.Enabled = false
            end
        end
    end
    hideOthers()
    local hideConnection = RunService.RenderStepped:Connect(hideOthers)
    CharacterLock.lock("Intro")

    local character = player.Character or player.CharacterAdded:Wait()
    local rootPart = character:WaitForChild("HumanoidRootPart", 8)
    local oldFov = camera.FieldOfView
    camera.CameraType = Enum.CameraType.Scriptable
    waitForOffice()

    -- Where to film: the office front on the player's own plot ---------------------------
    local level = ClientState.get("Level") or 1
    local depth = HQCatalog.Stages[HQLayout.stageFor(level)].Depth
    local function at(x, y, z)
        return PlotLayout.myPoint(Vector3.new(x, y, -z))
    end
    local sign = PlotLayout.myPoint(Onboarding.signPoint(level))
    -- A shot: Pose(alpha, seconds into the shot) -> camera position, look-at point; Ends (s);
    -- Fov or FovFrom/FovTo; Cut "swipe" | "flash" | "whip" on the way in; Shake (handheld).
    local function move(from, to, fromLook, toLook)
        return function(alpha)
            return from:Lerp(to, alpha), fromLook:Lerp(toLook, alpha)
        end
    end
    local houseShots = {
        -- wide and high, from across the street: the whole house, then closer to its front
        -- (the old low start sat behind a street sign post, and the first frame was that post)
        { Pose = move(at(-20, 22, depth + 80), at(-8, 13, depth + 50), at(0, 8, depth - 12), at(0, 8, depth)), FovFrom = 64, FovTo = 60, Shake = 0.5, Cut = "swipe" },
        -- close: along the grimy windows and the junk to the broken sign
        { Pose = move(at(24, 4, depth + 12), at(5, 9.5, depth + 11), at(12, 5, depth), sign), FovFrom = 55, FovTo = 50, Shake = 0.4, Cut = "swipe" },
    }
    if LONG then
        -- let the loading screen go first: it sits on top and would hide the street shot on
        -- a slow device (the black cover stays up meanwhile)
        local waited = os.clock()
        while playerGui:FindFirstChild("LoadingScreen") and os.clock() - waited < 12 do
            task.wait(0.1)
        end
    end
    -- The street scene: the parked car nearest the office front that stands by a street drives
    -- in again (Arrivals.replay) and three quick shots film it: alongside it on the lane, from
    -- the far kerb as it turns into the bay, then a low close-up of its nose.
    local streetCar, streetCam = nil, nil
    if LONG then
        local front = at(0, 0, depth + 20)
        local bestDistance = 110
        local folder = Workspace:FindFirstChild("Violations")
        for _, car in if folder then folder:GetChildren() else {} do
            local ground = car:GetAttribute("Ground")
            if car:IsA("Model") and typeof(ground) == "CFrame" and not car:GetAttribute("Handled") and not car:GetAttribute("Ticketed") then
                local distance = (ground.Position - front).Magnitude
                local street = distance < bestDistance and Arrivals.streetOf(ground)
                if street then
                    streetCar, bestDistance = car, distance
                    local final = ground.Position
                    local look = Vector3.new(ground.LookVector.X, 0, ground.LookVector.Z)
                    local dir = if street.Dir:Dot(look) >= 0 then street.Dir else -street.Dir
                    local across = Vector3.new(street.Center.X - final.X, 0, street.Center.Z - final.Z).Unit
                    local spot = final + dir * 16 + across * (street.Lateral + 7) + Vector3.new(0, 4, 0)
                    local nose = look.Unit
                    local side = Vector3.new(-nose.Z, 0, nose.X)
                    streetCam = { Dir = dir, Across = across, Spot = spot, Final = final, Nose = nose, Side = side }
                end
            end
        end
    end
    local shots = {}
    local city = 0
    if streetCar then
        local c = streetCam
        local up = Vector3.new(0, 1, 0)
        local function carAt()
            return if streetCar.Parent then streetCar:GetPivot().Position else c.Final
        end
        city = STREET
        -- 1 tracking: low beside the car as it comes down the lane, a little ahead of it
        table.insert(shots, { Ends = 2.1, FovFrom = 48, FovTo = 62, Shake = 0.8, Pose = function()
            local car = carAt()
            return car + c.Dir * 9 + c.Across * 7.5 + up * 2, car + up * 1.1
        end })
        -- 2 the far kerb: it swings into the bay, the lens pushes in
        table.insert(shots, { Ends = 4.7, FovFrom = 62, FovTo = 44, Shake = 0.5, Cut = "flash", Pose = function(alpha)
            return c.Spot - c.Dir * (alpha * 4) + up * alpha, carAt() + up * 1.4
        end })
        -- 3 a low close-up of its nose and number plate, sliding across, shallow focus
        local size = streetCar:GetExtentsSize()
        local half = math.max(size.X, size.Z) / 2
        table.insert(shots, { Ends = STREET, FovFrom = 42, FovTo = 38, Shake = 0.35, Cut = "flash", Pose = function(alpha)
            local from = c.Final + c.Nose * (half + 5.5) + c.Side * 3.8 + up * 1.4
            local to = c.Final + c.Nose * (half + 4.5) - c.Side * 1.6 + up * 1.7
            return from:Lerp(to, alpha), c.Final + c.Nose * (half - 1.5) + up * 1.3
        end })
        houseShots[1].Cut = "whip"
    end
    houseShots[1].Ends = city + HOUSE_WIDE
    houseShots[2].Ends = city + HOUSE_WIDE + HOUSE_CLOSE
    for _, shot in houseShots do
        table.insert(shots, shot)
    end
    local SHOT1_END, SHOT2_END = houseShots[1].Ends, houseShots[2].Ends
    local LINES = { -- { shown from, hidden at, the big line, the yellow line under it }
        { city + 1, SHOT1_END + 1, "intro.uncle.line", "intro.uncle.goal" },
    }
    if streetCar then
        table.insert(LINES, 1, { 2.4, STREET - 0.25, "intro.city.line", "intro.city.goal" })
        Arrivals.replay(streetCar, STREET_DRIVE)
    end

    -- Film look while it plays: a warmer, punchier grade and shallow focus (this client's
    -- Lighting only; removed in finish)
    local Lighting = game:GetService("Lighting")
    local grade = Instance.new("ColorCorrectionEffect")
    grade.Name = "IntroGrade"
    grade.Contrast = 0.14
    grade.Saturation = 0.18
    grade.TintColor = Color3.fromRGB(255, 244, 232)
    grade.Parent = Lighting
    local focus = Instance.new("DepthOfFieldEffect")
    focus.Name = "IntroFocus"
    focus.FarIntensity = 0.35
    focus.NearIntensity = 0.2
    focus.InFocusRadius = 14
    focus.FocusDistance = 30
    focus.Parent = Lighting
    -- the white flash of a hard cut
    local flash = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 40, Parent = barsGui })

    -- Timeline ---------------------------------------------------------------------------
    local finished = false
    local holding, hold = false, 0
    local startedAt = os.clock()
    local shotIndex = 0
    tween(cover, 0.8, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)

    local function cameraAt(t)
        local index = 1
        while shots[index] and t > shots[index].Ends do
            index += 1
        end
        index = math.min(index, #shots)
        local shot = shots[index]
        local begins = if index == 1 then 0 else shots[index - 1].Ends
        local into = t - begins
        local alpha = smooth(into / (shot.Ends - begins))
        if index ~= shotIndex then
            shotIndex = index
            if shot.Cut == "flash" then
                flash.BackgroundTransparency = 0.25
                tween(flash, 0.28, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
                Sfx.playPitched("Swipe", 1.25)
            elseif shot.Cut then
                Sfx.play("Swipe")
            end
        end
        local position, look = shot.Pose(alpha, into)
        local frame = CFrame.lookAt(position, look)
        if shot.Cut == "whip" and into < 0.5 then
            -- a whip pan: the shot starts swung far to the side and snaps onto the house
            local swing = 1 - math.pow(2, -10 * (into / 0.5))
            frame *= CFrame.Angles(0, math.rad(55) * (1 - swing), 0)
        end
        -- a little handheld drift, so no shot looks locked off
        local amount = (shot.Shake or 0) * 0.012
        if amount > 0 then
            frame *= CFrame.Angles(math.noise(t * 0.8, 1.3) * amount, math.noise(t * 0.8, 7.1) * amount, math.noise(t * 0.6, 3.7) * amount * 0.6)
        end
        camera.CFrame = frame
        camera.FieldOfView = if shot.Fov then shot.Fov else shot.FovFrom + (shot.FovTo - shot.FovFrom) * alpha
        focus.FocusDistance = (look - position).Magnitude
    end
    local lineIndex, lineShown = 1, false
    local stepConnection = RunService.RenderStepped:Connect(function()
        if finished then
            return
        end
        local t = os.clock() - startedAt
        cameraAt(math.min(t, SHOT2_END))
        local line = LINES[lineIndex]
        if not line then
            return
        end
        if t >= line[1] and not lineShown then
            lineShown = true
            Locale.bind(story, "Text", K(line[3]))
            Locale.bind(goal, "Text", K(line[4]))
            -- the line slams in: from big and see-through down to its size with a bounce
            lineBox.Position = UDim2.new(0.5, 0, 1 - BAR, -18)
            fit()
            local base = lineScale.Scale
            lineScale.Scale = base * 1.4
            tween(lineBox, 0.3, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
            tween(lineScale, 0.5, { Scale = base }, Enum.EasingStyle.Back)
        elseif t >= line[2] and lineShown then
            lineShown = false
            lineIndex += 1
            tween(lineBox, 0.5, { GroupTransparency = 1 })
        end
    end)

    -- Hand over: glide down behind the warden, then the player has the controls ----------
    local function finish(skipped)
        if finished then
            return
        end
        finished = true
        stepConnection:Disconnect()
        fitConnection:Disconnect()
        -- the film look fades back to the normal picture during the handover
        tween(grade, HANDOVER, { Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }, Enum.EasingStyle.Quad)
        tween(focus, HANDOVER, { FarIntensity = 0, NearIntensity = 0 }, Enum.EasingStyle.Quad)
        task.delay(HANDOVER + 0.1, function()
            grade:Destroy()
            focus:Destroy()
        end)
        tween(lineBox, 0.3, { GroupTransparency = 1 })
        tween(skip, 0.2, { BackgroundTransparency = 1 })
        skip.Visible = false
        tween(barTop, 0.5, { Position = UDim2.fromScale(0, -BAR) })
        tween(barBottom, 0.5, { Position = UDim2.fromScale(0, 1 + BAR) })
        -- Sgt. Max takes over the camera and greets the new warden (AssistantController);
        -- the rest of the UI stays hidden and the character still until he is done.
        local greeted = false
        if UiBus.has("AssistantWelcome") then
            local ok, result = pcall(UiBus.call, "AssistantWelcome")
            greeted = ok and result == true
            if not ok then
                warn("[Intro] assistant welcome failed:", result)
            end
        end
        local back = rootPart and rootPart.Parent
            and CFrame.lookAt(rootPart.Position - rootPart.CFrame.LookVector * 13 + Vector3.new(0, 5, 0), rootPart.Position + Vector3.new(0, 1.5, 0))
        if back then
            local t = tween(camera, if skipped then 0.5 else HANDOVER, { CFrame = back, FieldOfView = oldFov }, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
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
        CharacterLock.unlock("Intro")
        UiBus.set("IntroPlaying", false)
        Sfx.play("Success")
        -- no big card here: the guide card and its arrow take over at once (Max has said
        -- hello already when he greeted)
        if not greeted then
            UiBus.call("Notify", K("welcome.new", { name = player.DisplayName }), { Icon = "\u{1F44B}", Quiet = true, Tone = "good" })
        end
        task.delay(0.6, function()
            gui:Destroy()
        end)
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
        hold = if holding then hold + dt else math.max(hold - dt * 2, 0)
        skipFill.Size = UDim2.fromScale(math.clamp(hold / holdSeconds, 0, 1), 1)
        if hold >= holdSeconds then
            task.spawn(finish, true)
        end
    end)

    while not finished and os.clock() - startedAt < SHOT2_END do
        task.wait()
    end
    finish(false)
end

-- Big "Welcome back, {name}!" in the middle of the screen, then into the notification bar.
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
