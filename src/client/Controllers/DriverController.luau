--!nonstrict
--[[
    DriverController - the drivers who come back to their car (server: DriverService).
    Kept small on screen: the driver is in the world and talks in a speech bubble over their
    head; only the runner's countdown is a strip at the top.

      Runner   the inspect view says a driver is running back (view.Driver): a civilian
               (Drivers/DriverRig) hurries from behind the warden to the car, shouting, and
               a small countdown sits at the top of the screen. Decide in time: "Caught in
               the act!" and the driver sulks off. Too slow: they jump in and drive off.
      Excuse   a correct ticket came back with result.Excuse: once the inspection closes the
               driver walks up and their speech bubble tells the story, with the one fact
               the warden notices and two buttons: Dismiss (1, a warning) / Give ticket (2).
               DriverResponse tells the outcome (Busted / Fooled / Thanks / Complaint): the
               driver reacts in the bubble, "+$" / "-$" floats up, a short toast says why.

    InspectController calls UiBus "DriverInspect"(plate, driver, car) when it opens a car and
    "DriverDecided"(plate, answer) after a decision. Texts: driver.* and excuse.*.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local DriverRig = require(Client:WaitForChild("Drivers"):WaitForChild("DriverRig"))
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token
local T = Ui.Theme

local RUN_DISTANCE = 34 -- studs the runner starts away from the car
local WALK_UP_DISTANCE = 16 -- the excuse driver starts this far from the warden
local WALK_SPEED = 9
local BUBBLE_WIDTH, BUBBLE_HEIGHT = 290, 158
local SHOUTS = 3

local OUTCOME_LOOK = {
    Busted = { Icon = "\u{1F6A8}", Good = true, Sound = "Cash", Line = "driver.react.Busted", Pose = "sulk" },
    Fooled = { Icon = "\u{1F926}", Good = false, Sound = "Error", Line = "driver.react.Fooled", Pose = "wave" },
    Thanks = { Icon = "\u{1F49B}", Good = true, Sound = "Success", Line = "driver.react.Thanks", Pose = "wave" },
    Complaint = { Icon = "\u{1F4E2}", Good = false, Sound = "Error", Line = "driver.react.Complaint", Pose = "sulk" },
}

local DriverController = {}

local player = Players.LocalPlayer
local folder = nil
local runners = {} -- [plate] = { Rig, Start, Deadline, Total, Done }

local function flat(vector)
    local v = Vector3.new(vector.X, 0, vector.Z)
    return if v.Magnitude > 1e-3 then v.Unit else Vector3.new(0, 0, -1)
end

local function rootPart()
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function ignoreList(extra)
    local list = { folder }
    for _, other in Players:GetPlayers() do
        if other.Character then
            table.insert(list, other.Character)
        end
    end
    if extra then
        table.insert(list, extra)
    end
    return list
end

local function ground(position, extra)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = ignoreList(extra)
    params.FilterType = Enum.RaycastFilterType.Exclude
    local hit = Workspace:Raycast(position + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), params)
    return if hit then hit.Position else position
end

-- Nothing solid between two points at waist height (walls, lamp posts, other cars)?
local function clear(from, to, extra)
    local params = RaycastParams.new()
    params.FilterDescendantsInstances = ignoreList(extra)
    params.FilterType = Enum.RaycastFilterType.Exclude
    local a, b = from + Vector3.new(0, 2.5, 0), to + Vector3.new(0, 2.5, 0)
    return Workspace:Raycast(a, b - a, params) == nil
end

-- A start point `distance` studs from `centre`, on the far side of it as seen from `target`,
-- with a clear straight line to the target.
local function startFor(centre, target, distance, carModel)
    local away = flat(centre - target)
    for _, degrees in { 0, 35, -35, 70, -70, 110, -110, 160 } do
        local direction = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(away)
        local point = ground(centre + direction * distance, carModel)
        if math.abs(point.Y - target.Y) < 6 and clear(point, target, carModel) then
            return point
        end
    end
    return ground(centre + away * (distance * 0.4), carModel)
end

local function spawnRig(at, look)
    local rig = DriverRig.build()
    rig:place(CFrame.lookAt(at, Vector3.new(look.X, at.Y, look.Z)))
    rig.Model.Parent = folder
    rig:loadTracks()
    return rig
end

-- Walks a rig in a straight line; yields until there (or `cancel()` says stop).
local function walk(rig, to, speed, cancel)
    local from = rig.Base.Position
    local distance = (to - from).Magnitude
    if distance < 0.2 then
        return
    end
    local direction = flat(to - from)
    rig:setWalking(true, speed)
    local travelled = 0
    while travelled < distance and rig.Model.Parent and not (cancel and cancel()) do
        travelled = math.min(travelled + RunService.Heartbeat:Wait() * speed, distance)
        local position = from:Lerp(to, travelled / distance)
        rig:place(CFrame.lookAt(position, position + direction))
    end
    rig:setWalking(false)
end

local function faceTowards(rig, point)
    local base = rig.Base.Position
    rig:place(CFrame.lookAt(base, base + flat(point - base)))
end

-- "+$60" / "-$120" floating up from the driver's head.
local function floatMoney(rig, amount)
    if amount == 0 then
        return
    end
    local tag = Instance.new("BillboardGui")
    tag.Size = UDim2.fromOffset(160, 40)
    tag.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
    tag.AlwaysOnTop = true
    tag.LightInfluence = 0
    tag.Adornee = rig.Parts.Head
    tag.Parent = folder
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.FredokaOne
    label.TextScaled = true
    label.TextColor3 = if amount > 0 then Color3.fromRGB(80, 230, 120) else Color3.fromRGB(255, 110, 100)
    label.TextStrokeTransparency = 0.2
    label.Text = (if amount > 0 then "+" else "-") .. Format.money(math.abs(amount))
    label.Parent = tag
    TweenService:Create(tag, TweenInfo.new(1.8, Enum.EasingStyle.Quad), { StudsOffsetWorldSpace = Vector3.new(0, 7, 0) }):Play()
    TweenService:Create(label, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
    task.delay(1.9, function()
        tag:Destroy()
    end)
end

-- Runner countdown strip -------------------------------------------------------------------

local countdown, countdownFill, countdownText

local function buildCountdown()
    local gui = Ui.new("ScreenGui", {
        Name = "Drivers",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 220, -- over the inspection (10) and Sgt. Max (210)
        Parent = player:WaitForChild("PlayerGui"),
    })
    countdown = Ui.new("Frame", {
        Name = "Countdown",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 10),
        Size = UDim2.fromOffset(300, 40),
        BackgroundColor3 = Color3.fromRGB(150, 24, 30),
        BackgroundTransparency = 0.05,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(countdown, 14)
    Ui.stroke(countdown, Color3.fromRGB(255, 120, 110), 1.5)
    local scale = Ui.new("UIScale", { Parent = countdown })
    countdownText = Ui.text(countdown, "", 16, {
        Position = UDim2.fromOffset(12, 3),
        Size = UDim2.new(1, -24, 0, 24),
        Font = Enum.Font.FredokaOne,
        TextColor3 = Color3.new(1, 1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(countdownText)
    local track = Ui.new("Frame", {
        Position = UDim2.new(0, 12, 1, -10),
        Size = UDim2.new(1, -24, 0, 5),
        BackgroundColor3 = Color3.fromRGB(70, 10, 14),
        BorderSizePixel = 0,
        Parent = countdown,
    })
    Ui.corner(track, 3)
    countdownFill = Ui.new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(255, 214, 60),
        BorderSizePixel = 0,
        Parent = track,
    })
    Ui.corner(countdownFill, 3)
    local camera = Workspace.CurrentCamera
    local function fit()
        scale.Scale = math.clamp(camera.ViewportSize.X / 900, 0.7, 1)
    end
    camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    fit()
end

-- Runner -------------------------------------------------------------------------------------

local function endRunner(plate, how)
    local runner = runners[plate]
    if not runner or runner.Done then
        return
    end
    runner.Done = how
    local rig = runner.Rig
    if how == "Caught" then
        -- stops dead, sulks, then trudges off the way they came
        local root = rootPart()
        if root then
            faceTowards(rig, root.Position)
        end
        rig:rest()
        rig:sulk()
        rig:say(K("driver.sulk"), 2.4)
        task.delay(2.4, function()
            if rig.Model.Parent then
                rig:rest()
                walk(rig, runner.Start, WALK_SPEED * 0.6)
                rig:fadeOut(0.6)
            end
        end)
    elseif how == "Escaped" then
        rig:say(K("driver.gotaway"), 1.2)
        task.delay(0.6, function()
            rig:fadeOut(0.4) -- gets in; the server drives the car off
        end)
    else -- a wrong call: they just get in and go
        rig:say(K("driver.wrong"), 1.5)
        task.delay(1.2, function()
            rig:fadeOut(0.5)
        end)
    end
end

local function startRunner(plate, driver, carModel)
    if runners[plate] or not carModel or not carModel.PrimaryPart then
        return
    end
    local root = rootPart()
    if not root then
        return
    end
    local carPosition = carModel.PrimaryPart.Position
    local side = flat(root.Position - carPosition)
    local target = ground(carPosition + side * 4, carModel)
    local start = startFor(root.Position, target, RUN_DISTANCE - (root.Position - target).Magnitude * 0.5, carModel)
    local rig = spawnRig(start, target)
    local seconds = math.max(driver.Seconds or 0, 0.5)
    local runner = { Rig = rig, Start = start, Deadline = os.clock() + seconds, Total = driver.Total or seconds }
    runners[plate] = runner
    rig:wave()
    rig:say(K("driver.shout." .. math.random(1, SHOUTS)), 2.5)
    Sfx.play("Notify")
    task.delay(0.6, function()
        rig:rest()
    end)
    -- hurry over so as to reach the car right at the deadline
    task.spawn(function()
        local distance = (target - start).Magnitude
        local speed = math.clamp(distance / seconds, 5, 26)
        walk(rig, target, speed, function()
            return runner.Done ~= nil
        end)
        if not runner.Done then
            faceTowards(rig, carPosition)
        end
    end)
end

-- every frame: the countdown strip for a runner on the way
local function stepCountdown()
    local shown = nil
    for plate, runner in runners do
        if not runner.Rig.Model.Parent then
            runners[plate] = nil
        elseif not runner.Done then
            shown = runner
            if runner.Deadline - os.clock() <= -0.3 then
                endRunner(plate, "Escaped")
            end
        end
    end
    if not shown then
        countdown.Visible = false
        return
    end
    local left = math.max(shown.Deadline - os.clock(), 0)
    countdown.Visible = true
    Locale.bind(countdownText, "Text", K("driver.coming", { seconds = string.format("%.1f", left) }))
    countdownFill.Size = UDim2.fromScale(math.clamp(left / math.max(shown.Total, 0.1), 0, 1), 1)
    countdown.BackgroundColor3 = if left < 3 and math.floor(left * 4) % 2 == 0 then Color3.fromRGB(200, 30, 36) else Color3.fromRGB(150, 24, 30)
end

-- Excuse: the driver's speech bubble with the two answers ------------------------------------

local answerNow = nil -- set while a bubble waits: answerNow("Stand" | "LetGo")

local function buildBubble(rig, view)
    local bubble = Instance.new("BillboardGui")
    bubble.Name = "DriverExcuse"
    bubble.Size = UDim2.fromOffset(BUBBLE_WIDTH, BUBBLE_HEIGHT)
    bubble.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
    bubble.SizeOffset = Vector2.new(0, 0.5) -- grows up from the head
    bubble.AlwaysOnTop = true
    bubble.LightInfluence = 0
    bubble.Active = true
    bubble.ResetOnSpawn = false
    bubble.Adornee = rig.Parts.Head
    bubble.Parent = player:WaitForChild("PlayerGui") -- in PlayerGui, so the buttons take clicks

    local card = Ui.new("Frame", {
        Size = UDim2.new(1, 0, 1, -12),
        BackgroundColor3 = Color3.new(1, 1, 1),
        Parent = bubble,
    })
    Ui.corner(card, 16)
    Ui.stroke(card, Color3.fromRGB(30, 34, 46), 2)
    local scale = Ui.new("UIScale", { Scale = 0.3, Parent = card })
    -- the tail pointing down at the driver
    local tail = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 1, -13),
        Size = UDim2.fromOffset(18, 18),
        Rotation = 45,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ZIndex = 0,
        Parent = bubble,
    })
    Ui.stroke(tail, Color3.fromRGB(30, 34, 46), 2)

    local claim = Ui.text(card, Locale.format("\u{201C}{claim}\u{201D}", { claim = view.Claim }), 16, {
        Position = UDim2.fromOffset(12, 8),
        Size = UDim2.new(1, -24, 0, 40),
        Font = Enum.Font.FredokaOne,
        TextColor3 = Color3.fromRGB(28, 30, 40),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    })
    Ui.new("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 9, Parent = claim })
    claim.TextScaled = true
    -- what the warden notices: the clue that tells if the story is true
    local fact = Ui.new("Frame", {
        Position = UDim2.fromOffset(10, 50),
        Size = UDim2.new(1, -20, 0, 34),
        BackgroundColor3 = Color3.fromRGB(232, 238, 250),
        Parent = card,
    })
    Ui.corner(fact, 10)
    Ui.text(fact, "\u{1F50E}" .. ((view.Fact and view.Fact.Icon) or ""), 15, {
        Position = UDim2.fromOffset(6, 0),
        Size = UDim2.new(0, 40, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local factText = Ui.text(fact, (view.Fact and view.Fact.Text) or "", 12, {
        Position = UDim2.fromOffset(46, 2),
        Size = UDim2.new(1, -52, 1, -4),
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.fromRGB(40, 70, 140),
        TextYAlignment = Enum.TextYAlignment.Center,
    })
    Ui.new("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 8, Parent = factText })
    factText.TextScaled = true

    local function button(x, token, color, choice)
        local b = Ui.new("TextButton", {
            Name = choice,
            Position = UDim2.new(x, if x == 0 then 10 else 4, 1, -54),
            Size = UDim2.new(0.5, -14, 0, 40), -- a thumb-sized target on a phone
            BackgroundColor3 = color,
            AutoButtonColor = false,
            Font = Enum.Font.FredokaOne,
            Text = "",
            TextSize = 15,
            TextColor3 = Color3.new(1, 1, 1),
            Parent = card,
        })
        Locale.bind(b, "Text", token)
        -- long translations ("Bigyan ng tiket") shrink instead of spilling out
        b.TextScaled = true
        Ui.new("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 9, Parent = b })
        Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = b })
        Ui.corner(b, 10)
        Anim.press(b, "Click")
        b.Activated:Connect(function()
            if answerNow then
                answerNow(choice)
            end
        end)
        return b
    end
    -- the user's order: Dismiss on the left (1), Give ticket on the right (2)
    button(0, K("excuse.letgo"), Color3.fromRGB(70, 110, 190), "LetGo")
    button(0.5, K("excuse.stand"), Color3.fromRGB(214, 74, 58), "Stand")
    local bar = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 14, 1, -6),
        Size = UDim2.new(1, -28, 0, 4),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        Parent = card,
    })
    Ui.corner(bar, 2)
    Anim.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
    return bubble, bar, card
end

local busyExcuse = false
local firstExcuse = true

local function runExcuse(plate, view)
    if busyExcuse then
        return
    end
    busyExcuse = true
    -- from now until it is answered, Sgt. Max's radio and pop-ups (daily reward ...) wait
    UiBus.set("ExcuseOpen", true)
    local received = os.clock()
    -- after the inspection's result has gone
    while UiBus.get("InspectOpen") and os.clock() - received < 5 do
        task.wait(0.1)
    end
    local root = rootPart()
    if not root then
        UiBus.set("ExcuseOpen", false)
        busyExcuse = false
        return
    end
    -- the driver walks up in front of the warden, where the camera looks, so they are seen
    -- (a little to the side, or the warden would hide them from the camera)
    local look = flat(Workspace.CurrentCamera.CFrame.LookVector)
    local side = look:Cross(Vector3.yAxis)
    local meet = ground(root.Position + look * 5 + side * 4)
    local start = startFor(meet, root.Position, WALK_UP_DISTANCE)
    local rig = spawnRig(start, meet)
    rig:wave()
    rig:say(K("driver.shout.1"), 1.6)
    task.delay(0.5, function()
        rig:rest()
    end)
    walk(rig, meet, WALK_SPEED * 1.3)
    faceTowards(rig, root.Position)
    rig:sulk()

    local bubble, bar = buildBubble(rig, view)
    Sfx.play("Notify")

    local seconds = math.max((view.Seconds or 12) - (os.clock() - received) + 3, 4)
    local deadline = os.clock() + seconds
    local answered = nil
    answerNow = function(choice)
        if not answered then
            answered = choice
        end
    end
    while not answered and os.clock() < deadline and rig.Model.Parent do
        bar.Size = UDim2.new((deadline - os.clock()) / seconds, -28, 0, 4)
        RunService.Heartbeat:Wait()
    end
    answerNow = nil
    UiBus.set("ExcuseOpen", false)
    local choice = answered or "Stand"
    bubble:Destroy()
    local remote = Remotes.getFunction("DriverResponse")
    local ok, result = pcall(remote.InvokeServer, remote, plate, choice)
    rig:rest()
    if ok and type(result) == "table" and result.ok and OUTCOME_LOOK[result.Outcome] then
        local outcome = result.Outcome
        local lookOf = OUTCOME_LOOK[outcome]
        Sfx.play(lookOf.Sound)
        if lookOf.Pose == "wave" then
            rig:wave()
        else
            rig:sulk()
        end
        rig:say(K(lookOf.Line), 2.5)
        floatMoney(rig, result.Amount or 0)
        UiBus.call("Notify", Locale.format("{title} {text}", {
            title = K("excuse.outcome." .. outcome),
            text = K("excuse.result." .. outcome, { amount = Format.money(math.abs(result.Amount or 0)) }),
        }), { Icon = lookOf.Icon, Tone = if lookOf.Good then "good" else "bad" })
        if firstExcuse then
            -- the first time, Sgt. Max explains the trick for the next one
            firstExcuse = false
            task.delay(2.8, function()
                UiBus.call("AssistantSay", { "assistant.driver.excuse" })
            end)
        end
    end
    task.wait(2.6)
    if rig.Model.Parent then
        rig:rest()
        walk(rig, start, WALK_SPEED)
        rig:fadeOut(0.6)
    end
    busyExcuse = false
end

function DriverController.start()
    folder = Instance.new("Folder")
    folder.Name = "Drivers"
    folder.Parent = Workspace
    buildCountdown()

    -- keys for the bubble: 1 = Dismiss, 2 = Give ticket (number keys come in as "processed":
    -- Roblox's backpack listens to them too, so that flag is not checked)
    UserInputService.InputBegan:Connect(function(input)
        if not answerNow or UserInputService:GetFocusedTextBox() then
            return
        end
        local key = input.KeyCode
        if key == Enum.KeyCode.One or key == Enum.KeyCode.KeypadOne or key == Enum.KeyCode.ButtonX then
            answerNow("LetGo")
        elseif key == Enum.KeyCode.Two or key == Enum.KeyCode.KeypadTwo or key == Enum.KeyCode.ButtonY then
            answerNow("Stand")
        end
    end)

    UiBus.register("DriverInspect", function(plate, driver, carModel)
        if type(driver) == "table" and driver.Kind == "Runner" and plate then
            startRunner(plate, driver, carModel)
        end
    end)
    UiBus.register("DriverDecided", function(plate, answer)
        if type(answer) ~= "table" or not plate then
            return
        end
        if runners[plate] then
            if answer.Escaped then
                endRunner(plate, "Escaped")
            elseif answer.Caught then
                endRunner(plate, "Caught")
                -- the inspection's result already says "Caught in the act!": just the why
                UiBus.call("Notify", K("driver.caught_sub"), { Icon = "\u{1F6A8}", Tone = "good" })
            else
                endRunner(plate, "Wrong")
            end
        end
        if answer.Excuse then
            task.spawn(runExcuse, plate, answer.Excuse)
        end
    end)
    RunService.Heartbeat:Connect(stepCountdown)
end

return DriverController
