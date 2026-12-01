--!nonstrict
--[[
    IntroController - the opening of a new player's first visit (max 30 s), then the
    welcome. Story: "Your uncle left you this place." (Shared/Onboarding)

      0-8 s    the situation: a slow camera on the uncle's run-down office (broken sign,
               grimy windows, junk by the door - HQRendererCore draws it while the guide is
               on steps 1-3). One short line: "Your uncle left you this place. Make it the
               best Traffic Warden HQ." It stays only a few seconds.
      8 s ->   Sgt. Max, the HQ assistant, greets the new warden (AssistantController's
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

local K = Locale.token

local OFFICE_WAIT = 6 -- seconds to wait for the plot and the drawn office before filming
local YELLOW = Color3.fromRGB(255, 214, 60)
local TITLE_FONT = Enum.Font.FredokaOne
local BAR = 0.11 -- letterbox bar height (share of the screen)

-- The timeline, in seconds from the start.
local SHOT1_END = 4.6 -- wide: from the street up to the office front
local SHOT2_END = 8 -- close: along the grimy windows to the broken sign
local LINE_IN, LINE_OUT = 1, 5.6 -- the story line is on screen in between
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
    local cover = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 50, Parent = gui })
    local barTop = Ui.new("Frame", { Size = UDim2.fromScale(1, BAR), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 10, Parent = gui })
    local barBottom = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.fromScale(1, BAR),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 10,
        Parent = gui,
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
    local shots = {
        -- wide, low, from across the street: the whole sorry front comes closer
        { From = at(-30, 5, depth + 48), FromLook = at(0, 7, depth), To = at(-13, 7, depth + 27), ToLook = sign, Fov = 62, Ends = SHOT1_END },
        -- close: along the grimy windows and the junk to the broken sign
        { From = at(24, 4, depth + 12), FromLook = at(12, 5, depth), To = at(5, 9.5, depth + 11), ToLook = sign, Fov = 55, Ends = SHOT2_END },
    }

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
        local shot = shots[math.min(index, #shots)]
        local begins = if index == 1 then 0 else shots[index - 1].Ends
        local alpha = smooth((t - begins) / (shot.Ends - begins))
        if index ~= shotIndex then
            shotIndex = index
            Sfx.play("Swipe")
        end
        local position = shot.From:Lerp(shot.To, alpha)
        local look = shot.FromLook:Lerp(shot.ToLook, alpha)
        camera.CFrame = CFrame.lookAt(position, look)
        camera.FieldOfView = shot.Fov
    end
    local lineShown, lineHidden = false, false
    local stepConnection = RunService.RenderStepped:Connect(function()
        if finished then
            return
        end
        local t = os.clock() - startedAt
        cameraAt(math.min(t, SHOT2_END))
        if t >= LINE_IN and not lineShown then
            lineShown = true
            lineBox.Position = UDim2.new(0.5, 0, 1 - BAR, -6)
            tween(lineBox, 0.6, { GroupTransparency = 0, Position = UDim2.new(0.5, 0, 1 - BAR, -18) })
        elseif t >= LINE_OUT and not lineHidden then
            lineHidden = true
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
