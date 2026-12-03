--!nonstrict
--[[
    RideController - riding the skateboard and the e-scooter (Config.Ride, RideService).

    Bar at the bottom of the screen: one button per board (locked ones show their level),
    Z gets on / off the board chosen last. The server builds the board and sets the
    character attribute "Riding"; this client then drives its own character:

      * controls like the patrol car (VehicleController): W = throttle, S = brake and, once
        stopped, reverse; A / D turn the board itself, not towards the camera. With the stick
        on touch / gamepad: up / down = throttle, left / right = steering
      * momentum: the speed builds with Accel (less near the top speed, like the car's
        engine) and the board rolls on (Coast) when you let go
      * steering rate drops with speed (TurnSlow -> TurnFast), so fast turns are wide arcs;
        at standstill the board still pivots slowly; reversing steers the other way
      * the camera turns with the board (and slowly swings in behind it while rolling
        forward), so W always goes "into the screen" like in the car
      * hitting a wall drops the speed to what the character really moves
      * the Humanoid still walks (WalkSpeed = |speed|, Move = heading, AutoRotate off and the
        root faced along the board), so stairs, slopes, jumping (Space, JumpHeight x
        JumpBoost) and collisions work as usual

    The default Animate script pauses while riding; Ride/RideAnimator animates every rider
    on every client (skate push, arm swing, leaning into turns, hands on the scooter's bar).
    Every Config.Ride.Tricks.Every-th jump on the skateboard is a trick: played here at once and
    sent to the server (RideTrick) so the other players see it too.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local FrameBudget = require(Util:WaitForChild("FrameBudget"))
local CharacterLock = require(Util:WaitForChild("CharacterLock"))
local RideAnimator = require(Client:WaitForChild("Ride"):WaitForChild("RideAnimator"))

local L, K = Locale.get, Locale.token
local R = Config.Ride

local WALL_SECONDS = 0.15 -- this long almost not moving while pushing = hit something
local RENDER_STEP = "RideDrive"

local RideController = {}

local player = Players.LocalPlayer
local riding = nil -- the kind I ride (my character's "Riding" attribute)
local chosen = R.Order[1]
local speed, heading = 0, Vector3.new(0, 0, -1)
local wallTime = 0
local jumps = 0 -- jumps on the skateboard since getting on (every few is a trick)
local saved = nil -- { WalkSpeed, JumpHeight, JumpPower } while riding
local busy = false

local function flat(vector)
    local v = Vector3.new(vector.X, 0, vector.Z)
    return if v.Magnitude > 1e-4 then v.Unit else nil
end

-- Signed angle (radians, + = to the left seen from above) from flat unit `from` to `to`.
local function yawBetween(from, to)
    local angle = math.acos(math.clamp(from:Dot(to), -1, 1))
    return if from:Cross(to).Y >= 0 then angle else -angle
end

local function rotateYaw(vector, angle)
    return CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(vector)
end

-- Turn the camera about the character by `angle` (the board turned, the view goes along).
local function turnCamera(camera, pivot, angle)
    if math.abs(angle) < 1e-5 or camera.CameraType ~= Enum.CameraType.Custom then
        return
    end
    camera.CFrame = CFrame.new(pivot) * CFrame.fromAxisAngle(Vector3.yAxis, angle) * CFrame.new(-pivot) * camera.CFrame
end

local function myHumanoid()
    local character = player.Character
    return character and character:FindFirstChildOfClass("Humanoid"), character and character:FindFirstChild("HumanoidRootPart")
end

-- Driving -------------------------------------------------------------------------------------

local function drive(dt)
    local humanoid, root = myHumanoid()
    local spec = riding and R.Kinds[riding]
    if not humanoid or not root or not spec or humanoid.Health <= 0 then
        return
    end
    if CharacterLock.isLocked() then
        speed = 0 -- build mode / intro: the board stands still (CharacterLock holds the humanoid)
        RideAnimator.setLocalPushing(false)
        return
    end
    dt = math.min(dt, 1 / 15)
    local base = humanoid:GetAttribute("BaseWalkSpeed") or (saved and saved.WalkSpeed) or Config.Stats.WalkSpeed
    local top = math.max(spec.MaxSpeed, base + R.MinOverWalk)

    -- WASD / the stick as throttle and steering, like the car's DriveSeat. The engine's own
    -- controls write the input into MoveDirection (camera-relative) every frame before this
    -- step runs (there is no PlayerModule to ask), so take it back into the camera's frame.
    local camera = Workspace.CurrentCamera
    local look = camera and (flat(camera.CFrame.LookVector) or flat(camera.CFrame.UpVector)) or heading
    local right = Vector3.new(-look.Z, 0, look.X)
    local wish = humanoid.MoveDirection
    local throttle = math.clamp(wish:Dot(look), -1, 1)
    local steer = math.clamp(wish:Dot(right), -1, 1)
    -- keys straight from the keyboard: W is forward whichever way the camera looks, like the car
    if not UserInputService:GetFocusedTextBox() then
        local function down(a, b)
            return if UserInputService:IsKeyDown(a) or UserInputService:IsKeyDown(b) then 1 else 0
        end
        local keyThrottle = down(Enum.KeyCode.W, Enum.KeyCode.Up) - down(Enum.KeyCode.S, Enum.KeyCode.Down)
        local keySteer = down(Enum.KeyCode.D, Enum.KeyCode.Right) - down(Enum.KeyCode.A, Enum.KeyCode.Left)
        if keyThrottle ~= 0 or keySteer ~= 0 then
            throttle, steer = keyThrottle, keySteer
        end
    end
    local grounded = humanoid.FloorMaterial ~= Enum.Material.Air

    -- throttle / brake / reverse: the car's rules (VehicleController.simulate)
    if grounded then
        local push, brake = 0, 0
        if throttle > 0.05 then
            if speed < -0.5 then
                brake = spec.Brake * throttle
            else
                push = spec.Accel * throttle * math.max(1 - (speed / top) ^ 2, 0.15)
                if speed >= top then
                    push = 0
                end
            end
        elseif throttle < -0.05 then
            if speed > 0.5 then
                brake = spec.Brake * -throttle
            elseif speed > -spec.ReverseSpeed then
                push = spec.Accel * 0.6 * throttle
            end
        else
            brake = spec.Coast
        end
        speed += push * dt
        -- a brake stops the board but never pushes it backwards
        speed -= math.sign(speed) * math.min(brake * dt, math.abs(speed))
        speed = math.clamp(speed, -spec.ReverseSpeed, top)
    end

    RideAnimator.setLocalPushing(grounded and throttle > 0.05 and speed > -0.5 and speed < top * 0.97)

    -- steering: slower at speed, a slow pivot when standing, mirrored when reversing
    local turned = 0
    if math.abs(steer) > 0.05 then
        local fraction = math.clamp(math.abs(speed) / top, 0, 1)
        local rate = spec.TurnSlow + (spec.TurnFast - spec.TurnSlow) * fraction
        local pivot = math.clamp(math.abs(speed) / 4, R.StandTurn, 1)
        turned = -steer * rate * pivot * dt * (if speed < -0.5 then -1 else 1)
        heading = rotateYaw(heading, turned)
    end

    -- ran into something: take the speed the character really has
    local velocity = root.AssemblyLinearVelocity
    local actual = Vector3.new(velocity.X, 0, velocity.Z):Dot(heading)
    if grounded and math.abs(speed) > 8 and math.abs(actual) < math.abs(speed) * 0.3 then
        wallTime += dt
        if wallTime > WALL_SECONDS then
            speed = actual
            wallTime = 0
        end
    else
        wallTime = 0
    end

    humanoid.AutoRotate = false
    humanoid.WalkSpeed = math.max(math.abs(speed), 0.01)
    humanoid:Move(if math.abs(speed) > 0.25 then heading * math.sign(speed) else Vector3.zero, false)
    -- face along the board, also when rolling backwards (keeps the velocity)
    root.CFrame = CFrame.lookAlong(root.Position, heading)

    -- the camera goes along with the board; rolling forward it also swings in behind it
    if camera then
        local follow = turned
        local dragging = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        if look and speed > 6 and not dragging then
            local behind = yawBetween(look, heading)
            local fraction = math.clamp(speed / top, 0, 1)
            follow += math.clamp(behind, -1, 1) * R.CameraFollow * fraction * dt
        end
        turnCamera(camera, root.Position, follow)
    end
    UiBus.set("RideSpeed", math.abs(speed))
end

local function setAnimate(character, enabled)
    local animate = character and character:FindFirstChild("Animate")
    if animate and animate:IsA("LocalScript") then
        animate.Enabled = enabled
    end
    if not enabled then
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if animator then
            for _, track in animator:GetPlayingAnimationTracks() do
                track:Stop(0.15)
            end
        end
    end
end

local function startRiding(kind)
    local humanoid, root = myHumanoid()
    local spec = R.Kinds[kind]
    if not humanoid or not root or not spec then
        return
    end
    if not saved then
        saved = { WalkSpeed = humanoid.WalkSpeed, JumpHeight = humanoid.JumpHeight, JumpPower = humanoid.JumpPower, AutoRotate = humanoid.AutoRotate }
    end
    riding = kind
    chosen = kind
    humanoid.JumpHeight = saved.JumpHeight * spec.JumpBoost
    humanoid.JumpPower = saved.JumpPower * spec.JumpBoost
    -- the board points where the warden faces; walking speed carries over
    heading = flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
    jumps = 0
    local velocity = root.AssemblyLinearVelocity
    speed = math.max(Vector3.new(velocity.X, 0, velocity.Z):Dot(heading), 0)
    wallTime = 0
    setAnimate(player.Character, false)
    RunService:UnbindFromRenderStep(RENDER_STEP)
    -- after the control script (Input priority) has called Move: ours wins
    RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Character.Value + 5, FrameBudget.wrap("RideDrive", drive))
    Sfx.play("Swipe")
end

local function stopRiding()
    RunService:UnbindFromRenderStep(RENDER_STEP)
    local humanoid = myHumanoid()
    if humanoid and saved then
        humanoid.WalkSpeed = humanoid:GetAttribute("BaseWalkSpeed") or saved.WalkSpeed
        humanoid.JumpHeight = saved.JumpHeight
        humanoid.JumpPower = saved.JumpPower
        humanoid.AutoRotate = saved.AutoRotate ~= false
    end
    if player.Character then
        setAnimate(player.Character, true)
    end
    riding = nil
    saved = nil
    speed = 0
    RideAnimator.setLocalPushing(false)
    UiBus.set("RideSpeed", 0)
end

local refreshBar -- the button bar, below

-- A refused ride goes to the notification bar like every other message (spamming the key
-- gives one message there: NotificationController drops repeats).
local function refuse(reason)
    Sfx.play("Error")
    if reason then
        UiBus.call("Notify", reason, { Icon = "\u{26A0}\u{FE0F}", Tone = "bad" })
    end
end

local function request(kind)
    if busy then
        return
    end
    busy = true
    local remote = Remotes.getFunction("RideToggle")
    local ok, result = pcall(remote.InvokeServer, remote, kind)
    busy = false
    if not ok or type(result) ~= "table" then
        return
    end
    if not result.ok then
        refuse(result.reason)
    end
end

local function toggle(kind)
    kind = kind or chosen
    if riding and riding == kind then
        request(nil)
    elseif riding and math.abs(speed) > R.SwitchMaxSpeed then
        -- no jumping from the skateboard onto the scooter mid-roll: stop first
        refuse(K("ride.reason.moving"))
    else
        chosen = kind
        request(kind)
    end
end

local function watchCharacter(character)
    if riding then
        stopRiding()
    end
    local function onRiding()
        local kind = character:GetAttribute("Riding")
        if kind and R.Kinds[kind] then
            startRiding(kind)
        elseif riding then
            stopRiding()
        end
        if refreshBar then
            refreshBar()
        end
    end
    character:GetAttributeChangedSignal("Riding"):Connect(onRiding)
    onRiding()
    local humanoid = character:WaitForChild("Humanoid", 10)
    if humanoid then
        humanoid.StateChanged:Connect(function(_, new)
            if new ~= Enum.HumanoidStateType.Jumping or riding ~= "Skateboard" or CharacterLock.isLocked() then
                return
            end
            jumps += 1
            if jumps % R.Tricks.Every == 0 then
                local kinds = R.Tricks.Kinds
                local kind = kinds[math.random(1, #kinds)]
                RideAnimator.playTrick(character, kind)
                Remotes.get("RideTrick"):FireServer(kind)
            end
        end)
    end
end

-- The bar ------------------------------------------------------------------------------------

-- A small column of round icon buttons on the right, under or beside the HUD's side buttons;
-- on phones and tablets a row at the left under the money and level, next to the city
-- event (phones: with the call-car button). A locked ride shows a lock and its level; the
-- active one glows amber.
local BUTTON = 44
local LEFT_MARGIN = 14 -- touch: the row's gap to the left edge (the HUD's margin)

local function buildBar()
    local T = Ui.Theme
    local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
    local gui = Ui.new("ScreenGui", {
        Name = "RideBar",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 2,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local bar = Ui.new("Frame", {
        Name = "Bar",
        AnchorPoint = Vector2.new(0.5, 0),
        Size = UDim2.fromOffset(BUTTON + 10, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.Surface,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(bar, 16)
    Ui.stroke(bar, T.CardStroke, 1)
    Ui.padding(bar, 5, 5)
    local barList = Ui.list(bar, 6, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center)
    barList.VerticalAlignment = Enum.VerticalAlignment.Center
    local scale = Ui.new("UIScale", { Parent = bar })

    local keyHint = Ui.text(bar, R.ToggleKey.Name, 11, {
        Name = "Key",
        Size = UDim2.fromOffset(22, 18),
        BackgroundColor3 = T.Text,
        BackgroundTransparency = 0,
        Font = Enum.Font.FredokaOne,
        TextColor3 = T.Background,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        LayoutOrder = 0,
        Visible = UserInputService.KeyboardEnabled,
    })
    Ui.corner(keyHint, 6)

    local buttons = {}
    for index, kind in R.Order do
        local spec = R.Kinds[kind]
        local button = Ui.new("TextButton", {
            Name = "Ride_" .. kind,
            Size = UDim2.fromOffset(BUTTON, BUTTON),
            BackgroundColor3 = T.Tile,
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = index,
            Parent = bar,
        })
        Ui.corner(button, BUTTON // 2)
        local stroke = Ui.stroke(button, T.CardStroke, 2)
        local icon = Ui.text(button, spec.Icon, 22, {
            Size = UDim2.fromScale(1, 1),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        -- locked: a lock and the level, small, under the icon
        local lock = Ui.text(button, "", 10, {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, 2),
            Size = UDim2.new(1, 6, 0, 14),
            BackgroundColor3 = T.Background,
            BackgroundTransparency = 0.1,
            Font = Enum.Font.GothamBlack,
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            Visible = false,
        })
        Ui.corner(lock, 7)
        Anim.press(button, "Click")
        button.Activated:Connect(function()
            toggle(kind)
        end)
        buttons[kind] = { Button = button, Stroke = stroke, Icon = icon, Lock = lock, Spec = spec }
    end

    -- Phones: calling the patrol car sits here with the rides (the HUD's phone column has no
    -- room for it); everywhere else it is the HUD's Car side button.
    local carButton = Ui.new("TextButton", {
        Name = "CallCar",
        Size = UDim2.fromOffset(BUTTON, BUTTON),
        BackgroundColor3 = T.Tile,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = -1,
        Visible = false,
        Parent = bar,
    })
    Ui.corner(carButton, BUTTON // 2)
    Ui.stroke(carButton, T.CardStroke, 2)
    Ui.text(carButton, "\u{1F693}", 22, {
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Anim.press(carButton, "Click")
    carButton.Activated:Connect(function()
        UiBus.call("CallCar")
    end)
    local function refreshPhoneButtons()
        local phone = UiBus.get("HudPhone") == true
        carButton.Visible = phone and UiBus.get("HasCar") == true
        keyHint.Visible = UserInputService.KeyboardEnabled and not phone
    end
    UiBus.observe("HudPhone", refreshPhoneButtons)
    UiBus.observe("HasCar", refreshPhoneButtons)

    function refreshBar()
        local level = ClientState.get("Level") or 1
        for kind, entry in buttons do
            local locked = level < entry.Spec.UnlockLevel
            local active = riding == kind
            entry.Button.BackgroundColor3 = if active then T.AccentDeep:Lerp(T.Card, 0.45) else T.Tile
            entry.Stroke.Color = if active then T.Accent elseif kind == chosen then T.SubText else T.CardStroke
            entry.Icon.TextTransparency = if locked then 0.55 else 0
            entry.Lock.Visible = locked
            if locked then
                Locale.bind(entry.Lock, "Text", Locale.format("\u{1F512} {lv}", { lv = K("ride.lv", { level = entry.Spec.UnlockLevel }) }))
            end
        end
    end
    ClientState.observe("Level", refreshBar)

    -- under the HUD's side buttons (Property is the last one), in line with them; the HUD
    -- keeps room for it there (HudController RIDE_RESERVE)
    local function place()
        local bottom = UiBus.get("HudSideBottom") or 400
        -- phones and tablets: a row at the left, under the money / level (and the tasks card
        -- on a tablet), next to the city event's chip (EventController reads "RideBarRight")
        local row = UiBus.get("HudPhone") == true or touch
        barList.FillDirection = if row then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
        bar.AutomaticSize = if row then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
        bar.Size = if row then UDim2.fromOffset(0, BUTTON + 10) else UDim2.fromOffset(BUTTON + 10, 0)
        if row then
            bar.AnchorPoint = Vector2.new(0, 0)
            bar.Position = UDim2.new(0, LEFT_MARGIN, 0, (UiBus.get("HudLeftBottom") or 150) + 8)
        elseif UiBus.get("HudRideBelow") == false then
            -- short screen: beside the column's foot, to its left
            bar.AnchorPoint = Vector2.new(1, 1)
            bar.Position = UDim2.new(1, -((UiBus.get("HudSideWidth") or 80) + 8), 0, bottom)
        else
            local x = UiBus.get("HudSideColumnX") or 46
            bar.AnchorPoint = Vector2.new(0.5, 0)
            bar.Position = UDim2.new(1, -x, 0, bottom + 10 * (UiBus.get("HudSideScale") or 1))
        end
    end
    for _, key in { "HudSideColumnX", "HudSideBottom", "HudSideScale", "HudRideBelow", "HudSideWidth", "HudPhone", "HudLeftBottom" } do
        UiBus.observe(key, place)
    end
    place()
    -- touch: where the row ends, so the city event's chip sits right of it (nil = no row)
    local function publishRight()
        local row = UiBus.get("HudPhone") == true or touch
        local shown = row and gui.Enabled and bar.Visible and bar.AbsoluteSize.X > 0
        UiBus.set("RideBarRight", if shown then math.ceil(bar.AbsolutePosition.X + bar.AbsoluteSize.X) else nil)
    end
    bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(publishRight)
    bar:GetPropertyChangedSignal("AbsolutePosition"):Connect(publishRight)
    bar:GetPropertyChangedSignal("Visible"):Connect(publishRight)
    gui:GetPropertyChangedSignal("Enabled"):Connect(publishRight)
    task.defer(publishRight)

    -- off the screen while it is in the way: in a car, the big map, the computer, the intro
    local function refreshVisible()
        gui.Enabled = not UiBus.get("InVehicle") and not UiBus.get("MapOpen") and not UiBus.get("ComputerOpen")
            and not UiBus.get("IntroPlaying") and not UiBus.get("InspectOpen") and not UiBus.get("TabletOpen")
    end
    for _, key in { "InVehicle", "MapOpen", "ComputerOpen", "IntroPlaying", "InspectOpen", "TabletOpen" } do
        UiBus.observe(key, refreshVisible)
    end

    local function fit()
        local camera = Workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        scale.Scale = if touch then 1 else math.clamp(viewport.Y / 900, 0.7, 1)
    end
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    fit()
    refreshBar()
end

function RideController.start()
    buildBar()
    player.CharacterAdded:Connect(watchCharacter)
    if player.Character then
        task.spawn(watchCharacter, player.Character)
    end
    UserInputService.InputBegan:Connect(function(input, processed)
        if processed or UserInputService:GetFocusedTextBox() then
            return
        end
        if input.KeyCode == R.ToggleKey then
            toggle(nil)
        end
    end)
    Locale.Changed:Connect(function()
        if refreshBar then
            refreshBar()
        end
    end)
    RunService.PreSimulation:Connect(FrameBudget.wrap("RideAnim", RideAnimator.step))
end

return RideController
