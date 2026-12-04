--!nonstrict
--[[
    AssistantController - Sergeant Max, the HQ assistant who teaches a new player the game.
    Story: Max was your uncle's partner; your uncle chose you to build the run-down office up,
    and Max shows you how (Shared/Onboarding, docs/GAME_DESIGN.md "Avaus").

    Max stands in front of the player's own office (AssistantRig, drawn only on this client):
      * first visit: by the spawn point, to greet the player. When the intro's camera part is
        over (IntroController calls UiBus "AssistantWelcome"), a short scene plays with the
        camera on him: hello (he waves), the uncle and the run-down office, what a warden
        does, and "see that car?" - the camera swings to the first car (lit up) and Max
        points at it. Then the player has the controls and Max walks to the front door.
      * otherwise: beside the front door, turning to face the player when they come close.
        Hold E ("Talk") to hear the current guide step again (after the guide: a tip).

    While the player plays, Max talks over the radio (DialoguePanel "Radio": the panel at
    the bottom of the screen, moving on by itself) whenever the guide (TutorialService,
    ClientState.Tutorial) moves to a new step: he cheers the step that was just done and says
    what to do next. In the car inspection he gives the "red clue" tip at the top of the
    screen. Nothing here is saved: the guide steps on the server stay the source of truth,
    so old saves and skipping (the guide's Skip button) work as before.

    The goodbye: when the guide is done (level 10), Max calls the player back over the radio
    and waits by the door with a big "!" seen from anywhere in the city. Talking to him then
    plays a last scene (well done, better cars = more XP, keep building, open new areas, have
    fun and get to work); he waves and walks off for good (TutorialService marks the save
    Graduated, so he is not there on the next visit either).

    Texts: assistant.* (locales/*_locale_assistant).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))
local Onboarding = require(Shared:WaitForChild("Onboarding"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local AssistantFolder = Client:WaitForChild("Assistant")
local AssistantRig = require(AssistantFolder:WaitForChild("AssistantRig"))
local DialoguePanel = require(AssistantFolder:WaitForChild("DialoguePanel"))
local Util = Client:WaitForChild("Util")
local CameraHandback = require(Util:WaitForChild("CameraHandback"))
local CharacterLock = require(Util:WaitForChild("CharacterLock"))
local ClientState = require(Util:WaitForChild("ClientState"))
local FrameBudget = require(Util:WaitForChild("FrameBudget"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token

-- The guide's steps (Shared/Onboarding = TutorialService.STEPS).
local STEPS = Onboarding.STEPS

-- What Max says when the guide arrives at a step (the first line cheers the step just done).
local function stepLines(step)
    local cost = Format.money(Config.Intro.RepairCost)
    local fixup = Config.Intro.Fixups[1]
    local args = {
        cost = cost,
        n = Config.Intro.PatrolTickets,
        fixcost = Format.money(fixup.Cost),
        name = K("fixup." .. fixup.Id),
    }
    local lines = {
        Inspect = { "assistant.Inspect.1" },
        Decide = { "assistant.Inspect.1" },
        Repair = { "assistant.Repair.1", "assistant.Repair.2" },
        Patrol = { "assistant.Patrol.1", "assistant.Patrol.2" },
        Desk = { "assistant.Desk.after_patrol", "assistant.Desk.2" },
        Hire = { "assistant.Hire.1", "assistant.Hire.2" },
        Fixup = { "assistant.Fixup.1", "assistant.Fixup.2" },
        Property = { "assistant.Property.1" },
        Upgrade = { "assistant.Upgrade.1" },
        Level5 = { "assistant.Level5.1" },
        PatrolCar = { "assistant.PatrolCar.1" },
        Level10 = { "assistant.Level10.1" },
        Done = { "assistant.Done.1", "assistant.Done.2" },
    }
    local out = {}
    for _, key in lines[step] or {} do
        table.insert(out, { Text = K(key, args) })
    end
    return out
end
local TIP_COUNT = 6

-- Where Max stands, as offsets from HQCatalog.Origin (canonical: the front door is towards -Z).
local STREET = Vector3.new(-5, 0, -99) -- by the spawn point (PlotLayout.spawnCFrame: z -108.5)
local STREET_FACE = Vector3.new(0, 0, -108.5)
local DOOR_X = 9.5 -- beside the door, clear of the junk boxes (x 11.5+) and the toolbox (x -8)
-- studs in front of the facade: in front of the field-warden hire pad (OfficePadController,
-- x 10 at 6 studs out, radius 2.6), not on it
local DOOR_OUT = 11

local WALK_SPEED = 9
local FACE_PLAYER_DISTANCE = 22
local NEAR_CAR_DISTANCE = 20
local YELLOW = Color3.fromRGB(255, 204, 0)

-- Windows that cover the screen: the radio waits (and hides) while one is open.
local BUSY = {
    "TabletOpen", "UpgradesOpen", "CarsOpen", "PhoneOpen", "SettingsOpen", "ComputerOpen", "MapOpen", "PartyOpen",
    "LeaderboardOpen", "StarterOpen", "DailyOpen", "IntroPlaying", "WelcomeShowing", "InspectOpen",
    "ExcuseOpen", -- a driver's excuse (DriverController)
}

local AssistantController = {}

local player = Players.LocalPlayer
local rig = nil
local panel = nil
local folder = nil
local station = "Door"
local stationCF = CFrame.identity -- where that station is (cached: it needs a raycast)
local scene = false -- the welcome scene has the camera and Max
local walking = nil -- serial of the walk in progress
local turning = false
local carHighlight = nil
local nearCarHinted = false
local tipIndex = 0
local talkSerial = 0 -- the latest radio play (AssistantTalking stays on until it ends)
local callMarker = nil -- the "!" over Max while he waits to say goodbye
local leaving = false -- the goodbye is playing / Max is walking off
local talkPrompt = nil

local function tween(object, seconds, goal, style, direction)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.InOut), goal)
    t:Play()
    return t
end

local function flat(vector)
    local v = Vector3.new(vector.X, 0, vector.Z)
    return if v.Magnitude > 1e-3 then v.Unit else Vector3.new(0, 0, -1)
end

local function rootPart()
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function currentStep()
    local tutorial = ClientState.get("Tutorial")
    if not tutorial or not tutorial.Step then
        return nil
    end
    return STEPS[tutorial.Step] or "Done"
end

local function graduated()
    local tutorial = ClientState.get("Tutorial")
    return tutorial ~= nil and tutorial.Graduated == true
end

-- Guide done, goodbye not said yet: Max waits by the door for the player.
local function waitingForGoodbye()
    return currentStep() == "Done" and not graduated()
end

local function busy(allowInspect)
    for _, key in BUSY do
        if UiBus.get(key) and not (allowInspect and key == "InspectOpen") then
            return true
        end
    end
    return CharacterLock.isLocked() -- build mode
end

-- The ground under a point (the pavement or the lawn), ignoring Max and the players.
local function ground(position)
    local params = RaycastParams.new()
    local ignore = { folder }
    for _, other in Players:GetPlayers() do
        if other.Character then
            table.insert(ignore, other.Character)
        end
    end
    params.FilterDescendantsInstances = ignore
    params.FilterType = Enum.RaycastFilterType.Exclude
    local hit = Workspace:Raycast(position + Vector3.new(0, 25, 0), Vector3.new(0, -60, 0), params)
    return if hit then hit.Position else position
end

local function stationCFrame(name)
    local level = ClientState.get("Level") or 1
    local depth = HQCatalog.Stages[HQLayout.stageFor(level)].Depth
    local offset, face
    if name == "Street" then
        offset, face = STREET, STREET_FACE
    else
        -- turned a little towards the path to the street
        offset, face = Vector3.new(DOOR_X, 0, -(depth + DOOR_OUT)), Vector3.new(2, 0, -(depth + 40))
    end
    local position = ground(PlotLayout.myPoint(offset))
    local target = PlotLayout.myPoint(face)
    return CFrame.lookAt(position, Vector3.new(target.X, position.Y, target.Z))
end

-- Turns Max on the spot to look at a point.
local function faceTowards(point, seconds)
    if not rig then
        return
    end
    local base = rig.Base
    local look = flat(point - base.Position)
    local goal = CFrame.lookAt(base.Position, base.Position + look)
    rig.Base = goal
    if seconds and seconds > 0 then
        turning = true
        tween(rig.Parts.Root, seconds, { CFrame = goal * CFrame.new(0, 3, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out).Completed:Once(function()
            turning = false
        end)
    else
        rig:place(goal)
    end
end

-- Walks Max in a straight line (stations are on open pavement), then turns to `final`.
local function walkTo(final)
    if not rig then
        return
    end
    local serial = (walking or 0) + 1
    walking = serial
    task.spawn(function()
        local from = rig.Base.Position
        local to = final.Position
        local distance = (to - from).Magnitude
        if distance > 80 then
            rig:place(final) -- too far to walk (the office grew): just be there
            walking = nil
            return
        end
        local direction = flat(to - from)
        faceTowards(from + direction, 0.25)
        task.wait(0.2)
        rig:setWalking(true, WALK_SPEED)
        local travelled = 0
        while travelled < distance and walking == serial do
            travelled = math.min(travelled + RunService.Heartbeat:Wait() * WALK_SPEED, distance)
            local position = from:Lerp(to, travelled / distance)
            rig:place(CFrame.lookAt(position, position + direction))
        end
        if not rig then
            return -- gone meanwhile
        end
        rig:setWalking(false)
        if walking == serial then
            walking = nil
            tween(rig.Parts.Root, 0.4, { CFrame = final * CFrame.new(0, 3, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
            rig.Base = final
        end
    end)
end

local function goToStation(name, walk)
    station = name
    if not rig or scene then
        return
    end
    local cframe = stationCFrame(name)
    stationCF = cframe
    if walk then
        walkTo(cframe)
    else
        walking = nil
        rig:setWalking(false)
        rig:place(cframe)
    end
end

-- Name tag and a speech bubble over Max's head ---------------------------------------
local bubble = nil
local function buildTag()
    local tag = Instance.new("BillboardGui")
    tag.Name = "Tag"
    tag.Size = UDim2.fromOffset(170, 64)
    tag.StudsOffset = Vector3.new(0, 3.1, 0)
    tag.MaxDistance = 70
    tag.LightInfluence = 0
    tag.Adornee = rig.Parts.Head
    tag.Parent = rig.Model
    local name = Instance.new("TextLabel")
    name.BackgroundTransparency = 1
    name.Position = UDim2.fromOffset(0, 30)
    name.Size = UDim2.new(1, 0, 0, 22)
    name.Font = Enum.Font.FredokaOne
    name.TextSize = 20
    name.TextColor3 = Color3.fromRGB(255, 214, 60)
    name.TextStrokeTransparency = 0.3
    Locale.bind(name, "Text", K("assistant.name"))
    name.Parent = tag
    local role = Instance.new("TextLabel")
    role.BackgroundTransparency = 1
    role.Position = UDim2.fromOffset(0, 50)
    role.Size = UDim2.new(1, 0, 0, 14)
    role.Font = Enum.Font.GothamBlack
    role.TextSize = 11
    role.TextColor3 = Color3.new(1, 1, 1)
    role.TextStrokeTransparency = 0.4
    Locale.bind(role, "Text", K("assistant.role"))
    role.Parent = tag
    bubble = Instance.new("TextLabel")
    bubble.AnchorPoint = Vector2.new(0.5, 0)
    bubble.Position = UDim2.fromScale(0.5, 0)
    bubble.Size = UDim2.fromOffset(46, 28)
    bubble.BackgroundColor3 = Color3.new(1, 1, 1)
    bubble.Font = Enum.Font.GothamBlack
    bubble.TextSize = 20
    bubble.TextColor3 = Color3.fromRGB(30, 34, 44)
    bubble.Text = "..."
    bubble.Visible = false
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 14)
    corner.Parent = bubble
    bubble.Parent = tag

    -- the call to say goodbye: a bouncing "!" seen from across the city
    callMarker = Instance.new("BillboardGui")
    callMarker.Name = "Call"
    callMarker.Size = UDim2.fromOffset(54, 54)
    callMarker.StudsOffset = Vector3.new(0, 5.2, 0)
    callMarker.AlwaysOnTop = true
    callMarker.MaxDistance = 3000
    callMarker.LightInfluence = 0
    callMarker.Adornee = rig.Parts.Head
    callMarker.Enabled = false
    callMarker.Parent = rig.Model
    local mark = Instance.new("TextLabel")
    mark.AnchorPoint = Vector2.new(0.5, 0.5)
    mark.Position = UDim2.fromScale(0.5, 0.5)
    mark.Size = UDim2.fromScale(0.9, 0.9)
    mark.BackgroundColor3 = YELLOW
    mark.Font = Enum.Font.FredokaOne
    mark.TextScaled = true
    mark.TextColor3 = Color3.fromRGB(30, 34, 44)
    mark.Text = "!"
    local markCorner = Instance.new("UICorner")
    markCorner.CornerRadius = UDim.new(1, 0)
    markCorner.Parent = mark
    local markStroke = Instance.new("UIStroke")
    markStroke.Thickness = 3
    markStroke.Color = Color3.new(1, 1, 1)
    markStroke.Parent = mark
    mark.Parent = callMarker
    TweenService:Create(mark, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Position = UDim2.fromScale(0.5, 0.3) }):Play()
end

local function refreshCall()
    if callMarker then
        callMarker.Enabled = waitingForGoodbye() and not scene
    end
end

local function setTalking(talking)
    if rig then
        rig:setTalking(talking)
    end
    if bubble then
        bubble.Visible = talking
    end
end

-- Radio --------------------------------------------------------------------------------
local function say(lines, options)
    if not panel or #lines == 0 then
        return
    end
    options = options or {}
    talkSerial += 1
    local serial = talkSerial
    -- the daily reward / starter pack wait while Max talks (PopupGate)
    UiBus.set("AssistantTalking", true)
    task.spawn(function()
        panel:play(lines, {
            Mode = "Radio",
            Top = options.Top,
            Blocked = options.Blocked or function()
                return busy(false)
            end,
            OnTalking = setTalking,
        })
        if serial == talkSerial then
            UiBus.set("AssistantTalking", false)
        end
    end)
end

local function sayStep(step, withHello)
    local lines = stepLines(step)
    if withHello then
        table.insert(lines, 1, { Text = K("assistant.back", { name = player.DisplayName }) })
    end
    say(lines)
end

-- The guide moved on: cheer (if close) and say what's next.
local function onStep(step)
    if carHighlight and step ~= "Inspect" and step ~= "Decide" then
        carHighlight:Destroy()
        carHighlight = nil
    end
    if rig and not scene then
        local root = rootPart()
        if root and (root.Position - rig.Base.Position).Magnitude < 60 then
            rig:gesture(if step == "Done" then "Cheer" else "Nod")
        end
        if station == "Street" then
            goToStation("Door", true) -- the welcome never ran (or was cut short)
        end
    end
    if step == "Decide" then
        -- inside the inspection: the tip at the top of the screen, only while it is open
        say({ { Text = K("assistant.Decide.tip"), Hold = 12 } }, {
            Top = true,
            Blocked = function()
                return not UiBus.get("InspectOpen") or busy(true)
            end,
        })
        return
    end
    if step == "Inspect" then
        return -- the welcome said it; the "hold E" hint comes near the car
    end
    if step == "Done" then
        refreshCall()
        if waitingForGoodbye() then
            say({ { Text = K("assistant.grad.call", { name = player.DisplayName }) } })
        end
        return
    end
    say(stepLines(step))
end

-- Welcome scene ------------------------------------------------------------------------
local function lightCar(car)
    if carHighlight then
        carHighlight:Destroy()
    end
    local model = car and car.Parent
    if not model then
        return
    end
    carHighlight = Instance.new("Highlight")
    carHighlight.Adornee = model
    carHighlight.FillColor = YELLOW
    carHighlight.FillTransparency = 0.75
    carHighlight.OutlineColor = YELLOW
    carHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    carHighlight.Parent = model
    TweenService:Create(carHighlight, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { FillTransparency = 0.95, OutlineTransparency = 0.5 }):Play()
    -- gone with the car (ticketed, or towed away)
    model.AncestryChanged:Connect(function(_, parent)
        if not parent and carHighlight and carHighlight.Adornee == model then
            carHighlight:Destroy()
            carHighlight = nil
        end
    end)
end

-- Camera shots of the scene, from where Max and the warden stand.
local function shotFor(kind, car)
    local root = rootPart()
    if not root or not rig then
        return nil
    end
    local up = Vector3.yAxis
    local warden = root.Position
    local head = rig.Parts.Head.Position
    local toMax = flat(head - warden)
    local right = toMax:Cross(up)
    -- The dialogue panel covers the lower third of the screen: every shot looks at a point
    -- below its subject, so faces sit in the upper half.
    if kind == "Hello" then
        -- from beside the warden: the warden on the left, Max facing us on the right
        local from = warden - toMax * 4.5 + right * 4.5 + up * 1.6
        return CFrame.lookAt(from, head:Lerp(warden, 0.25) - up * 1.4), 50
    elseif kind == "Office" then
        -- high behind the two of them: Max pointing at the run-down front and its broken sign
        local sign = PlotLayout.myPoint(Onboarding.signPoint(ClientState.get("Level") or 1))
        local from = warden - toMax * 4 - right * 2 + up * 6
        return CFrame.lookAt(from, (sign - up * 5):Lerp(head, 0.5)), 60
    elseif kind == "Close" then
        -- rig.Base is where Max ends up facing (the Root may still be turning)
        local look = rig.Base.LookVector
        local side = look:Cross(up)
        return CFrame.lookAt(head + look * 9 - side * 2.6 + up * 0.3, head - up * 0.9), 40
    elseif kind == "Car" and car then
        -- over Max's shoulder as he points, the car up ahead
        local target = car.Position
        local toCar = flat(target - head)
        local side = toCar:Cross(up)
        local from = head - toCar * 7 + side * 5 + up * 3
        return CFrame.lookAt(from, target:Lerp(head, 0.2) - up * 2.5), 55
    elseif kind == "CarClose" and car then
        -- near the car itself, a little above (nothing of the office porch in the way)
        local target = car.Position
        local toMax = flat(head - target)
        local side = toMax:Cross(up)
        return CFrame.lookAt(target + toMax * 16 + side * 7 + up * 6, target), 50
    end
    return nil
end

local function welcome()
    local waited = 0
    while not (rig and panel) and waited < 6 do
        waited += task.wait(0.1)
    end
    local root = rootPart()
    local camera = Workspace.CurrentCamera
    if not (rig and panel and root) then
        return false
    end
    scene = true
    walking = nil
    rig:setWalking(false)
    local tag = rig.Model:FindFirstChild("Tag")
    if tag then
        tag.Enabled = false -- the panel's name plate says who is talking
    end
    -- Max by the spawn point, looking at the warden; the warden looking back at him
    station, stationCF = "Street", stationCFrame("Street")
    rig:place(stationCF)
    faceTowards(root.Position)
    root.CFrame = CFrame.lookAt(root.Position, Vector3.new(rig.Base.Position.X, root.Position.Y, rig.Base.Position.Z))
    camera.CameraType = Enum.CameraType.Scriptable

    local car = UiBus.call("TutorialCar")
    if car and (car.Position - root.Position).Magnitude > 140 then
        car = nil -- too far to film: the arrow will lead the way
    end
    local lines = {
        { Text = K("assistant.welcome.1", { name = player.DisplayName }), Shot = "Hello", Gesture = "Wave" },
        { Text = K("assistant.welcome.2"), Shot = "Office", Gesture = "Office" },
        { Text = K("assistant.welcome.3"), Shot = "Close", Gesture = "Nod" },
        { Text = K(if car then "assistant.welcome.4" else "assistant.welcome.4_nocar"), Shot = if car then "Car" else "Hello", Gesture = if car then "Car" else "Nod" },
    }
    local function onLine(_, line)
        -- Max turns first (to the warden, the office or the car), then the camera moves
        if line.Gesture == "Office" then
            faceTowards(PlotLayout.myPoint(Vector3.new(0, 0, 0)), 0.35)
            task.delay(0.3, function()
                rig:gesture("Point")
            end)
        elseif line.Gesture == "Car" and car then
            faceTowards(car.Position, 0.35)
            lightCar(car)
            task.delay(0.3, function()
                rig:gesture("Point")
            end)
        else
            faceTowards(root.Position, 0.35)
            rig:gesture(line.Gesture)
        end
        task.wait(0.05)
        local cframe, fov = shotFor(line.Shot, car)
        if cframe then
            Sfx.play("Swipe")
            tween(camera, 1.4, { CFrame = cframe, FieldOfView = fov })
        end
    end
    panel:play(lines, { Mode = "Scene", OnLine = onLine, OnTalking = setTalking })
    rig:gesture("Rest")
    -- hand over: the warden turned towards the car (the intro glides the camera behind them)
    local target = (car and car.Position) or (UiBus.call("TutorialCar") or {}).Position
    if target and root.Parent then
        root.CFrame = CFrame.lookAt(root.Position, Vector3.new(target.X, root.Position.Y, target.Z))
    end
    scene = false
    if tag then
        tag.Enabled = true
    end
    -- Max goes back to the door to wait
    task.delay(0.6, function()
        goToStation("Door", true)
    end)
    nearCarHinted = false
    return true
end

-- Goodbye scene ------------------------------------------------------------------------
local function confetti()
    if not rig then
        return
    end
    local emitter = Instance.new("ParticleEmitter")
    emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    emitter.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, YELLOW),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 200, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 160)),
    })
    emitter.Size = NumberSequence.new(0.5, 0.1)
    emitter.Lifetime = NumberRange.new(1, 1.6)
    emitter.Speed = NumberRange.new(14, 22)
    emitter.SpreadAngle = Vector2.new(45, 45)
    emitter.Acceleration = Vector3.new(0, -24, 0)
    emitter.Rate = 0
    emitter.LightEmission = 0.6
    emitter.EmissionDirection = Enum.NormalId.Top
    emitter.Parent = rig.Parts.Head
    emitter:Emit(60)
    task.delay(2, function()
        emitter:Destroy()
    end)
end

-- A happy little hop (two quick bounces of the whole rig).
local function hop()
    if not rig then
        return
    end
    local root = rig.Parts.Root
    local home = rig.Base * CFrame.new(0, 3, 0)
    task.spawn(function()
        for _ = 1, 2 do
            tween(root, 0.16, { CFrame = home * CFrame.new(0, 1.4, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out).Completed:Wait()
            tween(root, 0.16, { CFrame = home }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
        end
    end)
end

-- Max fades away and is gone for good (the panel stays for other radio lines).
local function leave()
    if not rig then
        return
    end
    local model = rig.Model
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") and part.Transparency < 1 then
            tween(part, 0.9, { Transparency = 1 })
        elseif part:IsA("Decal") then
            tween(part, 0.9, { Transparency = 1 })
        elseif part:IsA("BillboardGui") then
            part.Enabled = false
        end
    end
    rig = nil
    task.delay(1, function()
        if folder then
            folder:Destroy()
            folder = nil
        end
    end)
end

local function goodbye()
    local root = rootPart()
    local camera = Workspace.CurrentCamera
    if scene or not (rig and panel and root) then
        return
    end
    scene = true
    leaving = true
    walking = nil
    rig:setWalking(false)
    refreshCall()
    if talkPrompt then
        talkPrompt.Enabled = false
    end
    local tag = rig.Model:FindFirstChild("Tag")
    if tag then
        tag.Enabled = false
    end
    UiBus.set("AssistantTalking", true) -- the pop-ups wait (PopupGate)
    CharacterLock.lock("Assistant")
    -- a clean screen for the scene, like the intro: only the panel (AboveIntro) shows
    local playerGui = player:WaitForChild("PlayerGui")
    local hidden = {}
    local function hideOthers()
        for _, child in playerGui:GetChildren() do
            if child:IsA("ScreenGui") and child.Enabled and not child:GetAttribute("AboveIntro") then
                hidden[child] = true
                child.Enabled = false
            end
        end
    end
    hideOthers()
    local hideConnection = RunService.RenderStepped:Connect(hideOthers)
    faceTowards(root.Position)
    root.CFrame = CFrame.lookAt(root.Position, Vector3.new(rig.Base.Position.X, root.Position.Y, rig.Base.Position.Z))
    local savedFov = camera.FieldOfView
    camera.CameraType = Enum.CameraType.Scriptable

    -- the nearest parked car: "the fancier the car..." (no car close: Max just nods)
    local street = nil
    local violations = Workspace:FindFirstChild("Violations")
    local best = 120
    for _, car in if violations then violations:GetChildren() else {} do
        local distance = (car:GetPivot().Position - root.Position).Magnitude
        if distance < best then
            best = distance
            street = { Position = car:GetPivot().Position }
        end
    end
    local lines = {
        { Text = K("assistant.grad.1", { name = player.DisplayName }), Shot = "Hello", Gesture = "Cheer" },
        { Text = K("assistant.grad.2"), Shot = if street then "CarClose" else "Close", Gesture = if street then "Street" else "Nod" },
        { Text = K("assistant.grad.3"), Shot = "Office", Gesture = "Office" },
        { Text = K("assistant.grad.4"), Shot = "Close", Gesture = "Nod" },
        { Text = K("assistant.grad.5"), Shot = "Hello", Gesture = "Wave" },
    }
    local function onLine(_, line)
        if line.Gesture == "Office" then
            faceTowards(PlotLayout.myPoint(Vector3.new(0, 0, 0)), 0.35)
            task.delay(0.3, function()
                rig:gesture("Point")
            end)
        elseif line.Gesture == "Street" then
            faceTowards(street.Position, 0.35)
            task.delay(0.3, function()
                rig:gesture("Point")
            end)
        else
            faceTowards(root.Position, 0.35)
            rig:gesture(line.Gesture)
            if line.Gesture == "Cheer" then
                Sfx.play("LevelUp")
                confetti()
                hop()
            end
        end
        task.wait(0.05)
        local cframe, fov = shotFor(line.Shot, street)
        if cframe then
            Sfx.play("Swipe")
            tween(camera, 1.4, { CFrame = cframe, FieldOfView = fov })
        end
    end
    panel:play(lines, { Mode = "Scene", OnLine = onLine, OnTalking = setTalking })

    -- the save first, so Max is gone on the next visit even if the player leaves now
    task.spawn(function()
        pcall(function()
            Remotes.getFunction("AssistantGraduate"):InvokeServer()
        end)
    end)
    -- back to Roblox's own start view behind the warden (not Max's last shot)
    CameraHandback.restore(1.2, savedFov)
    hideConnection:Disconnect()
    for child in hidden do
        if child.Parent then
            child.Enabled = true
        end
    end
    CharacterLock.unlock("Assistant")
    scene = false
    UiBus.set("AssistantTalking", false)
    if not rig then
        return
    end
    -- a last wave, then Max walks off along the pavement and is gone
    rig:gesture("Rest")
    local from = rig.Base.Position
    local away = ground(from + rig.Base.RightVector * 30 + rig.Base.LookVector * 4)
    walkTo(CFrame.lookAt(away, away + flat(away - from)))
    local started = os.clock()
    while walking and os.clock() - started < 6 do
        task.wait(0.1)
    end
    leave()
end

-- Talking to Max (E) ---------------------------------------------------------------------
local function talk()
    if scene then
        return
    end
    if waitingForGoodbye() then
        task.spawn(goodbye)
        return
    end
    local root = rootPart()
    if root then
        faceTowards(root.Position, 0.3)
    end
    rig:gesture("Nod")
    local step = currentStep()
    if step and step ~= "Done" then
        say(stepLines(step))
    else
        tipIndex = tipIndex % TIP_COUNT + 1
        say({ { Text = K("assistant.tip." .. tipIndex) } })
    end
end

local function buildMax()
    folder = Instance.new("Folder")
    folder.Name = "Assistant"
    folder.Parent = Workspace
    rig = AssistantRig.build()
    local visit = ClientState.get("Visit")
    local tutorial = ClientState.get("Tutorial")
    local greeting = visit and visit.New == true and tutorial and tutorial.Step == 1
    station = if greeting then "Street" else "Door"
    stationCF = stationCFrame(station)
    rig:place(stationCF)
    rig.Model.Parent = folder
    rig:loadTracks()
    buildTag()
    -- the gesture of the clipboard arm and the idle are set; now the talk prompt
    local prompt = Instance.new("ProximityPrompt")
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = 10
    prompt.RequiresLineOfSight = false
    prompt.Style = Enum.ProximityPromptStyle.Default
    Locale.tagPrompt(prompt, "prompt.assistant_talk", "assistant.name")
    prompt.Parent = rig.Parts.Torso
    prompt.Triggered:Connect(talk)
    talkPrompt = prompt

    local portraitModel, portraitHead = rig:portrait()
    panel = DialoguePanel.new(portraitModel, portraitHead)
end

function AssistantController.start()
    UiBus.register("AssistantWelcome", welcome)
    -- other controllers let Max comment (keys of assistant.* lines), e.g. the first excuse
    UiBus.register("AssistantSay", function(keys)
        if scene or type(keys) ~= "table" then
            return
        end
        local lines = {}
        for _, key in keys do
            table.insert(lines, { Text = K(key) })
        end
        say(lines)
    end)
    task.spawn(function()
        if not PlotLayout.waitOwnPlot(30) then
            return
        end
        -- the save's state, so Max knows where to stand
        local waited = 0
        while not (ClientState.get("Tutorial") and ClientState.get("Visit")) and waited < 8 do
            waited += task.wait(0.2)
        end
        if graduated() then
            return -- Max said his goodbye: he is not at the HQ any more
        end
        buildMax()
        refreshCall()

        -- the guide moves on: Max says what's next
        local lastStep = currentStep()
        ClientState.observe("Tutorial", function()
            local step = currentStep()
            if step and step ~= lastStep then
                lastStep = step
                onStep(step)
            end
            refreshCall()
            if graduated() and rig and not scene and not leaving then
                leave() -- the guide was skipped (or the goodbye played in another session)
            end
        end)
        -- a returning player in the middle of the guide: where were we?
        local visit = ClientState.get("Visit")
        if lastStep and lastStep ~= "Done" and not (visit and visit.New) then
            task.delay(5, function()
                if currentStep() == lastStep then
                    sayStep(lastStep, true)
                end
            end)
        elseif waitingForGoodbye() then
            task.delay(5, function()
                if waitingForGoodbye() then
                    say({ { Text = K("assistant.grad.call", { name = player.DisplayName }) } })
                end
            end)
        end
        -- the office changes size with the level, and a party member works in another office
        ClientState.observe("Level", function()
            if station == "Door" and not walking then
                goToStation("Door", false)
            end
        end)
        player:GetAttributeChangedSignal("HQPlot"):Connect(function()
            goToStation("Door", false)
        end)

        -- every frame: face the warden when close; the "hold E" hint near the first car
        local nextCheck = 0
        RunService.Heartbeat:Connect(FrameBudget.wrap("Assistant", function(dt)
            local root = rootPart()
            if not rig or not root or scene then
                return
            end
            rig:loadTracks()
            local now = os.clock()
            if now >= nextCheck then
                nextCheck = now + 0.3
                local step = currentStep()
                if step == "Inspect" and not nearCarHinted and not panel:isPlaying() then
                    local car = UiBus.call("TutorialCar")
                    if car and (car.Position - root.Position).Magnitude < NEAR_CAR_DISTANCE then
                        nearCarHinted = true
                        say({ { Text = K("assistant.Inspect.near") } })
                    end
                end
            end
            if walking or turning then
                return
            end
            local offset = root.Position - rig.Base.Position
            if offset.Magnitude > 120 then
                return
            end
            local goal
            if offset.Magnitude < FACE_PLAYER_DISTANCE then
                goal = flat(offset)
            else
                goal = stationCF.LookVector
            end
            local look = rig.Base.LookVector
            local blended = look:Lerp(goal, math.clamp(dt * 5, 0, 1))
            if (blended - look).Magnitude > 1e-3 then
                rig:place(CFrame.lookAt(rig.Base.Position, rig.Base.Position + flat(blended)))
            end
        end))
    end)
end

return AssistantController
