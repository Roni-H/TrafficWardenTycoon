--!nonstrict
--[[
    TutorialController - the new-player guide on screen: a card at the top that says what
    to do next, and an arrow in the world that points at it (the nearest car to inspect,
    or the office computer). Progress comes from the server (ClientState.Tutorial, see
    TutorialService), so the card follows what the player really did.

    The card stays small: a few seconds after a step starts it shrinks to one line (icon,
    step, title); steps that only wait for a level shrink almost at once. Click the card to
    open or close it. It hides while the player drives (UiBus "Driving"). Phones: smaller,
    up in Roblox's top bar row (between its menu buttons and the top-right row).
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Onboarding = require(Shared:WaitForChild("Onboarding"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local ClientState = require(Util:WaitForChild("ClientState"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local L, K = Locale.get, Locale.token

-- The guide's steps (Shared/Onboarding, the same list TutorialService uses): the first work
-- day, street and office in turn.
local STEPS = Onboarding.STEPS
local ICONS = {
    Inspect = "\u{1F50D}", Decide = "\u{1F9FE}", Repair = "\u{1F527}", Patrol = "\u{1F46E}", Desk = "\u{1F5A5}\u{FE0F}",
    Hire = "\u{1F9D1}\u{200D}\u{1F4BC}", Fixup = "\u{1F9F9}", Property = "\u{1F3E0}", Upgrade = "\u{2B06}\u{FE0F}",
    Level5 = "\u{2B50}", PatrolCar = "\u{1F693}", Level10 = "\u{1F3C6}",
}
-- Where the world arrow points for each step.
local TARGET = {
    Inspect = "Car", Decide = "Car", Repair = "RepairKit", Patrol = "Car", Fixup = "RepairKit",
    Desk = "Pad_Desk", Hire = "Pad_Hire",
    Property = "Office", -- only while the player is away from the lot
}
-- Which on-screen button gets the spotlight (dimmed screen + arrow) for each step.
local SPOT = {
    Decide = "Answers",
    Property = "Property",
    Upgrade = "Store", PatrolCar = "Cars", -- patrol cars are sold in the Cars menu
}
local CARD_WIDTH = 360
local COMPACT_WIDTH = 300 -- the one-line card
local PHONE_SCALE = 0.78 -- phones: the card is smaller ...
local PHONE_TOP = 6 -- ... and sits this far from the screen's top, in the top bar row
local COLLAPSE_SECONDS = 9 -- a step's card shrinks to one line after this long
local REOPEN_SECONDS = 12 -- ... and this long after the player opens it again
-- Steps that just wait for the player to level up: nothing to read for a long time.
local WAIT_STEPS = { Level5 = true, Level10 = true }
-- Steps done by buying something in a window: that window closes when the step is done.
local CLOSE_AFTER = { Property = "CloseTablet", Upgrade = "CloseUpgrades", PatrolCar = "CloseCars" }
local WAIT_COLLAPSE_SECONDS = 3

local TutorialController = {}

function TutorialController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "Tutorial",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 6,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })

    local card = Ui.new("Frame", {
        Name = "Card",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 86),
        Size = UDim2.fromOffset(CARD_WIDTH, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 0.04,
        Parent = gui,
    })
    local stroke = Kit.surface(card, T.Accent, 16, 0.82)
    stroke.Color = T.Accent
    local scale = Ui.new("UIScale", { Parent = card })
    Ui.padding(card, 12, 14)

    local icon = Ui.new("Frame", {
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(38, 38),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = card,
    })
    Ui.corner(icon, 12)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.Accent, T.AccentDeep), Parent = icon })
    local iconLabel = Ui.text(icon, "", 20, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    local stepLabel = Ui.text(card, "", 13, {
        Position = UDim2.fromOffset(48, 0),
        Size = UDim2.new(1, -150, 0, 16),
        Font = Kit.Font.Display,
        TextColor3 = T.Accent,
        TextWrapped = false,
    })
    local titleLabel = Ui.text(card, "", 17, {
        Position = UDim2.fromOffset(48, 16),
        Size = UDim2.new(1, -48, 0, 22),
        Font = Kit.Font.Display,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local bodyLabel = Ui.text(card, "", 14, {
        Position = UDim2.fromOffset(48, 42),
        Size = UDim2.new(1, -48, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        TextColor3 = Kit.Ink.Caption,
    })
    -- step dots under the text
    local dots = Ui.new("Frame", {
        Position = UDim2.new(0, 48, 0, 0),
        Size = UDim2.new(1, -48, 0, 6),
        BackgroundTransparency = 1,
        Parent = card,
    })
    local dotList = Ui.list(dots, 4, Enum.FillDirection.Horizontal)
    dotList.VerticalAlignment = Enum.VerticalAlignment.Center
    local dotFrames = {}
    for index in STEPS do
        local dot = Ui.new("Frame", {
            Size = UDim2.new(1 / #STEPS, -4, 1, 0),
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            LayoutOrder = index,
            Parent = dots,
        })
        Ui.corner(dot, 3)
        dotFrames[index] = dot
    end
    -- the dots sit below the body text, wherever it ends
    local function placeDots()
        dots.Position = UDim2.fromOffset(48, 42 + bodyLabel.AbsoluteSize.Y / math.max(scale.Scale, 0.01) + 8)
    end
    bodyLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeDots)
    local spacer = Ui.new("Frame", { Name = "Spacer", BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1), Parent = card })
    local collapsed = false
    local function placeSpacer()
        spacer.Position = UDim2.fromOffset(0, if collapsed then 38 else dots.Position.Y.Offset + 6)
    end
    dots:GetPropertyChangedSignal("Position"):Connect(placeSpacer)

    -- Clicking anywhere on the card opens / closes it (the skip button sits on top).
    local toggle = Ui.new("TextButton", {
        Name = "Toggle",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Text = "",
        AutoButtonColor = false,
        Parent = card,
    })

    local skip = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, -2),
        Size = UDim2.fromOffset(0, 24),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.Tile,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        Text = "",
        TextSize = 13,
        TextColor3 = Kit.Ink.Caption,
        Parent = card,
    })
    Locale.bind(skip, "Text", K("tutorial.skip"))
    Ui.corner(skip, 12)
    Ui.padding(skip, 0, 10)
    local confirmSkip = false
    skip.Activated:Connect(function()
        if not confirmSkip then
            confirmSkip = true
            Locale.bind(skip, "Text", K("tutorial.skip_confirm"))
            skip.TextColor3 = T.Red
            task.delay(3, function()
                confirmSkip = false
                Locale.bind(skip, "Text", K("tutorial.skip"))
                skip.TextColor3 = Kit.Ink.Caption
            end)
            return
        end
        local remote = Remotes.getFunction("TutorialSkip")
        pcall(remote.InvokeServer, remote)
    end)

    local currentStep = nil
    local collapseSerial = 0
    local function setCollapsed(value)
        collapsed = value
        bodyLabel.Visible = not value
        dots.Visible = not value
        skip.Visible = not value and currentStep ~= nil
        card.Size = UDim2.fromOffset(if value then COMPACT_WIDTH else CARD_WIDTH, 0)
        placeSpacer()
    end
    local function collapseAfter(seconds)
        collapseSerial += 1
        local serial = collapseSerial
        task.delay(seconds, function()
            if serial == collapseSerial and currentStep ~= nil then
                setCollapsed(true)
            end
        end)
    end
    toggle.Activated:Connect(function()
        Sfx.play("Click")
        setCollapsed(not collapsed)
        if collapsed then
            collapseSerial += 1 -- closed by hand: no timer needed
        else
            collapseAfter(REOPEN_SECONDS)
        end
    end)

    -- World arrow --------------------------------------------------------------------
    local marker = Ui.new("BillboardGui", {
        Name = "TutorialMarker",
        Size = UDim2.fromOffset(120, 90),
        StudsOffsetWorldSpace = Vector3.new(0, 7, 0),
        AlwaysOnTop = true,
        LightInfluence = 0,
        Enabled = false,
        Parent = gui,
    })
    local arrow = Ui.text(marker, "\u{25BC}", 40, {
        Size = UDim2.new(1, 0, 0, 46),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = T.Accent,
        TextStrokeTransparency = 0.3,
        TextWrapped = false,
    })
    local distanceLabel = Ui.text(marker, "", 14, {
        Position = UDim2.fromOffset(0, 50),
        Size = UDim2.new(1, 0, 0, 20),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextStrokeTransparency = 0.4,
        TextWrapped = false,
    })
    local beamFrom = Instance.new("Attachment")
    beamFrom.Name = "TutorialFrom"
    local beamTo = Instance.new("Attachment")
    beamTo.Name = "TutorialTo"
    local beam = Instance.new("Beam")
    beam.Attachment0 = beamFrom
    beam.Attachment1 = beamTo
    beam.Color = ColorSequence.new(T.Accent)
    beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.2, 0.25), NumberSequenceKeypoint.new(1, 0.1) })
    beam.Width0 = 0.6
    beam.Width1 = 0.6
    beam.FaceCamera = true
    beam.LightEmission = 0.6
    beam.Texture = "rbxasset://textures/ui/Controls/RotateArrow.png"
    beam.TextureMode = Enum.TextureMode.Static
    beam.TextureLength = 3
    beam.TextureSpeed = 1.5
    beam.Enabled = false
    local anchor = Instance.new("Part")
    anchor.Name = "TutorialAnchor"
    anchor.Anchored = true
    anchor.CanCollide = false
    anchor.CanQuery = false
    anchor.CanTouch = false
    anchor.Transparency = 1
    anchor.Size = Vector3.new(0.2, 0.2, 0.2)
    anchor.Parent = Workspace
    beamTo.Parent = anchor
    beam.Parent = anchor

    -- "STEP DONE! +XP +$" pop under the card when the server pays a step
    local rewardLabel = Ui.text(gui, "", 22, {
        Name = "Reward",
        AnchorPoint = Vector2.new(0.5, 0),
        Size = UDim2.fromOffset(CARD_WIDTH + 80, 30),
        ZIndex = 5,
        Font = Kit.Font.Display,
        TextColor3 = Color3.fromRGB(80, 230, 120),
        TextStrokeTransparency = 0.2,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        TextTransparency = 1,
        Visible = false,
    })
    local rewardScale = Ui.new("UIScale", { Parent = rewardLabel })
    local lastRewardSerial = nil
    local function popReward(reward)
        Locale.bind(rewardLabel, "Text", K("tutorial.reward", { xp = reward.Xp or 0, money = Format.money(reward.Money or 0) }))
        -- under the card as it is now (it has just grown back to full size for the new step)
        local x = card.AbsolutePosition.X + card.AbsoluteSize.X / 2
        local y = card.AbsolutePosition.Y + card.AbsoluteSize.Y + 8
        rewardLabel.Position = UDim2.fromOffset(x, y)
        rewardLabel.Visible = true
        rewardLabel.TextTransparency = 0
        rewardLabel.TextStrokeTransparency = 0.2
        rewardScale.Scale = 0.5
        Anim.tween(rewardScale, 0.4, { Scale = 1.1 }, Enum.EasingStyle.Back)
        Sfx.play("Cash")
        task.delay(1.8, function()
            Anim.tween(rewardLabel, 0.5, { TextTransparency = 1, TextStrokeTransparency = 1, Position = UDim2.fromOffset(x, y - 18) })
        end)
    end

    local lastStepIndex = nil

    local function nearestCar(root)
        local folder = Workspace:FindFirstChild("Violations")
        local best, bestDistance = nil, math.huge
        if folder then
            for _, car in folder:GetChildren() do
                local owner = car:GetAttribute("OwnerId")
                if car.PrimaryPart and not car:GetAttribute("Ticketed") and not car:GetAttribute("Handled")
                    and (owner == nil or owner == player.UserId) then
                    local distance = (car.PrimaryPart.Position - root.Position).Magnitude
                    -- the very first car: lead the player to their rare one (the big reveal)
                    local rarity = car:GetAttribute("RarityId")
                    if currentStep == "Inspect" and rarity and rarity ~= "Basic" and distance < 400 then
                        distance -= 400
                    end
                    if distance < bestDistance then
                        best, bestDistance = car.PrimaryPart, distance
                    end
                end
            end
        end
        return best
    end

    local stickyCar = nil
    local function targetFor(step, root)
        local kind = TARGET[step]
        if kind == "Car" then
            local stickyModel = stickyCar and stickyCar.Parent
            if stickyModel and stickyModel.Parent and not stickyModel:GetAttribute("Ticketed") and not stickyModel:GetAttribute("Handled")
                and (stickyCar.Position - root.Position).Magnitude < 250 then
                return stickyCar.Position
            end
            stickyCar = nearestCar(root)
            return stickyCar and stickyCar.Position
        elseif kind == "Office" then
            if UiBus.get("PropertyInRange") or UiBus.get("TabletOpen") then
                return nil -- on the lot: the Property button is lit instead
            end
            return PlotLayout.myPoint(Vector3.new(0, 3, -30))
        elseif kind == "RepairKit" then
            local kit = UiBus.get("RepairKit") -- RepairController's toolbox
            return kit and kit.Parent and kit:GetPivot().Position + Vector3.new(0, 2, 0)
        elseif kind == "Computer" then
            local screen = CollectionService:GetTagged(Config.Company.ComputerTag)[1]
            return screen and screen.Position
        elseif kind then
            local pads = Workspace:FindFirstChild("OfficePads")
            local pad = pads and pads:FindFirstChild(kind)
            return pad and pad:GetPivot().Position
        end
        return nil
    end
    -- The car the arrow leads to (steps Inspect / Decide): Sgt. Max points at it too
    -- (AssistantController). Returns its PrimaryPart or nil.
    UiBus.register("TutorialCar", function()
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or (currentStep ~= "Inspect" and currentStep ~= "Decide") then
            return nil
        end
        return if targetFor(currentStep, root) then stickyCar else nil
    end)

    local function render()
        local tutorial = ClientState.get("Tutorial")
        local level = ClientState.get("Level") or 1
        if not tutorial then
            gui.Enabled = false
            return
        end
        local reward = tutorial.Reward
        local serial = reward and reward.Serial or 0
        if lastRewardSerial ~= nil and serial ~= lastRewardSerial and reward then
            task.delay(0.55, popReward, reward) -- after the card's own bounce
        end
        lastRewardSerial = serial
        local index = tutorial.Step
        local step = STEPS[index]
        local finished = step == nil
        local changed = lastStepIndex ~= nil and index ~= lastStepIndex
        local first = lastStepIndex == nil
        -- the thing the step asked for was just bought: close its window, so the player is
        -- straight back in the world (a moment later, so the purchase is seen)
        local closeWindow = changed and index > lastStepIndex and CLOSE_AFTER[STEPS[lastStepIndex] or ""]
        if closeWindow then
            task.delay(0.9, UiBus.call, closeWindow)
        end
        lastStepIndex = index
        currentStep = step

        if finished then
            if first then
                gui.Enabled = false -- finished earlier: nothing to show
                return
            end
            gui.Enabled = true
            iconLabel.Text = "\u{1F389}"
            stepLabel.Text = L("tutorial.complete_label")
            Locale.bind(titleLabel, "Text", K("tutorial.done.title"))
            Locale.bind(bodyLabel, "Text", K("tutorial.done.body"))
            collapseSerial += 1
            setCollapsed(false)
            skip.Visible = false
            for _, dot in dotFrames do
                dot.BackgroundColor3 = T.Green
            end
            task.delay(8, function()
                if currentStep == nil then
                    Anim.tween(card, 0.4, { Position = UDim2.new(0.5, 0, 0, -220) })
                    task.wait(0.45)
                    gui.Enabled = false
                end
            end)
            return
        end

        gui.Enabled = true
        if changed or first then
            setCollapsed(false)
            collapseAfter(if WAIT_STEPS[step] then WAIT_COLLAPSE_SECONDS else COLLAPSE_SECONDS)
        end
        skip.Visible = not collapsed
        iconLabel.Text = ICONS[step]
        stepLabel.Text = L("tutorial.step", { n = index, max = #STEPS })
        local fixup = Onboarding.pendingFixup(level, (ClientState.get("HQ") or {}).Fixups)
        local params = {
            n = ClientState.stat and ClientState.stat("RequiredPhotos") or 3,
            level = level,
            -- step Patrol: "Write 3 tickets (1/3)"
            count = tutorial.Count or 0,
            max = Config.Intro.PatrolTickets,
            -- step Fixup: the repair and its price
            cost = fixup and Format.money(fixup.Cost) or "",
            name = if fixup then K("fixup." .. fixup.Id) else "",
        }
        Locale.bind(titleLabel, "Text", K("tutorial." .. step .. ".title", params))
        Locale.bind(bodyLabel, "Text", K("tutorial." .. step .. ".body", params))
        for dotIndex, dot in dotFrames do
            dot.BackgroundColor3 = if dotIndex < index then T.Green elseif dotIndex == index then T.Accent else T.Tile
        end
        if changed then
            -- a little "done!" flash before the next step (it keeps the card's x: off centre
            -- on small screens)
            stroke.Color = T.Green
            local target = card.Position
            card.Position = target - UDim2.fromOffset(0, 16)
            Anim.tween(card, 0.45, { Position = target }, Enum.EasingStyle.Back)
            task.delay(0.9, function()
                stroke.Color = T.Accent
            end)
            stickyCar = nil
        end
    end
    for _, key in { "Tutorial", "Level", "Stats", "HQ" } do
        ClientState.observe(key, render)
    end

    -- Card position: fit() decides x and scale, the HUD's NEXT GOAL bar decides y (below).
    local cardY = 10
    local cardX = nil -- nil = centred on the screen
    local phoneY = nil -- phones: up in Roblox's top bar row (above the HUD's own top)
    local function placeCard()
        local y = phoneY or cardY
        card.Position = if cardX then UDim2.new(0, cardX, 0, y) else UDim2.new(0.5, 0, 0, y)
    end
    local function fit()
        local camera = Workspace.CurrentCamera
        local width = camera and camera.ViewportSize.X or 1280
        local topBarLeft = UiBus.get("TopBarLeft")
        if UiBus.get("HudPhone") == true and type(topBarLeft) == "number" then
            -- phones: a smaller card at the very top, in the top bar row between Roblox's
            -- menu buttons (and the HUD's pills under them) and the top-right buttons
            local left = math.max(GuiService.TopbarInset.Min.X, UiBus.get("HudLeftRight") or 0) + 8
            local room = topBarLeft - 8 - left
            scale.Scale = math.clamp(room / CARD_WIDTH, 0.5, PHONE_SCALE)
            cardX = math.floor(left + room / 2)
            phoneY = PHONE_TOP - GuiService:GetGuiInset().Y
            placeCard()
            return
        end
        phoneY = nil
        local left = UiBus.get("HudLeftRight") or 0
        -- the card sits at the top: clear of the side buttons (and the ride buttons beside
        -- them on a phone) and of the top-right row
        local side = UiBus.get("HudRightWidth") or UiBus.get("HudSideWidth") or 0
        local right = math.max(side, UiBus.get("TopBarWidth") or 0)
        local gap = width - left - right - 24
        if gap < CARD_WIDTH then
            -- would cover the HUD: shrink into the gap between the left stack and the buttons
            scale.Scale = math.clamp(gap / CARD_WIDTH, 0.6, 1)
            cardX = math.floor(left + 12 + gap / 2)
        else
            scale.Scale = math.clamp((width - 24) / CARD_WIDTH, 0.6, 1)
            cardX = nil
        end
        placeCard()
    end
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    UiBus.observe("HudLeftRight", fit)
    UiBus.observe("HudSideWidth", fit)
    UiBus.observe("HudRightWidth", fit)
    UiBus.observe("TopBarWidth", fit)
    UiBus.observe("TopBarLeft", fit)
    UiBus.observe("HudPhone", fit)
    GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
    fit()

    -- Arrow follows the target every frame.
    local bob = 0
    RunService.RenderStepped:Connect(FrameBudget.wrap("Tutorial", function(dt)
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local target = currentStep and root and targetFor(currentStep, root)
        if not target or not gui.Enabled then
            marker.Enabled = false
            beam.Enabled = false
            return
        end
        bob += dt * 4
        anchor.Position = target + Vector3.new(0, 1, 0)
        marker.Adornee = anchor
        marker.Enabled = true
        arrow.Position = UDim2.fromOffset(0, math.sin(bob) * 6)
        local distance = (target - root.Position).Magnitude
        distanceLabel.Text = string.format("%d m", math.floor(distance + 0.5))
        if beamFrom.Parent ~= root then
            beamFrom.Parent = root
            beamFrom.Position = Vector3.new(0, -2.2, 0)
        end
        beam.Enabled = distance > 14
    end))

    -- Card sits under the HUD's NEXT GOAL bar, centred; on screens too narrow for it between
    -- the left HUD stack and the right side buttons it shrinks and sits in that gap (fit).
    UiBus.observe("HudTopBottom", function(bottom)
        cardY = if type(bottom) == "number" and bottom > 0 then bottom + 8 else 10
        placeCard()
    end)

    -- The big welcome after the intro covers the same part of the screen (on a phone the
    -- two would overlap): the card waits and slides in once the welcome has gone.
    -- Driving hides it too: the road needs the screen.
    local welcomeShowing, drivingNow = false, false
    local function refreshCardVisible()
        if welcomeShowing or drivingNow then
            card.Visible = false
        elseif not card.Visible then
            card.Visible = true
            local target = card.Position
            card.Position = target - UDim2.fromOffset(0, 40)
            Anim.tween(card, 0.45, { Position = target }, Enum.EasingStyle.Back)
        end
    end
    UiBus.observe("WelcomeShowing", function(showing)
        welcomeShowing = showing == true
        refreshCardVisible()
    end)
    UiBus.observe("Driving", function(value)
        drivingNow = value == true
        refreshCardVisible()
    end)

    -- Spotlight: the rest of the screen dims a little and a big arrow shows what to press.
    local spotGui = Ui.new("ScreenGui", {
        Name = "TutorialSpotlight",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        -- the dim reaches every edge, under a phone's notch too
        ScreenInsets = Enum.ScreenInsets.None,
        DisplayOrder = 40,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local shades = {}
    for index = 1, 4 do
        shades[index] = Ui.new("Frame", {
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 0.5,
            BorderSizePixel = 0,
            Active = false,
            Parent = spotGui,
        })
    end
    local ring = Ui.new("Frame", { BackgroundTransparency = 1, Active = false, Parent = spotGui })
    Ui.corner(ring, 14)
    local ringStroke = Ui.stroke(ring, Color3.fromRGB(255, 214, 60), 4)
    local pointer = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(170, 120), Active = false, Parent = spotGui })
    local pointerArrow = Ui.text(pointer, "\u{1F449}", 56, {
        Size = UDim2.new(1, 0, 0, 64),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local pointerText = Ui.text(pointer, "", 18, {
        Position = UDim2.fromOffset(0, 66),
        Size = UDim2.new(1, 0, 0, 44),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = Color3.fromRGB(255, 214, 60),
        TextStrokeTransparency = 0.2,
    })

    local onScreen -- defined below
    local manual = nil
    UiBus.register("Spotlight", function(target, token, seconds)
        manual = if target then { Target = target, Token = token, Until = os.clock() + (seconds or 6) } else nil
    end)

    -- Visible all the way up, and inside every scrolling frame it sits in.
    function onScreen(gui)
        if gui.AbsoluteSize.X <= 0 then
            return false
        end
        local top, bottom = gui.AbsolutePosition.Y, gui.AbsolutePosition.Y + gui.AbsoluteSize.Y
        local node = gui
        while node and not node:IsA("LayerCollector") do
            if node:IsA("GuiObject") then
                if not node.Visible then
                    return false
                end
                if node ~= gui and node:IsA("ScrollingFrame") then
                    if top < node.AbsolutePosition.Y - 2 or bottom > node.AbsolutePosition.Y + node.AbsoluteSize.Y + 2 then
                        return false
                    end
                end
            end
            node = node.Parent
        end
        return true
    end

    local function spotTarget()
        if manual and manual.Target.Parent and os.clock() < manual.Until then
            return manual.Target, manual.Token
        end
        local kind = currentStep and SPOT[currentStep]
        if not kind or not gui.Enabled then
            return nil
        end
        if UiBus.get("StarterOpen") or UiBus.get("DailyOpen") or UiBus.get("IntroPlaying") then
            return nil -- a pop-up is on top: don't light up what's under it
        end
        local playerGui = player:FindFirstChild("PlayerGui")
        if kind == "Answers" then
            local inspect = playerGui and playerGui:FindFirstChild("Inspect")
            local answers = inspect and inspect.Enabled and inspect:FindFirstChild("Answers", true)
            if answers and answers.Visible and answers.AbsoluteSize.X > 0 then
                local result = inspect:FindFirstChild("Result", true)
                if result and result.Visible then
                    return nil
                end
                local panel = inspect:FindFirstChild("Panel", true)
                if panel and not panel.Visible then
                    return nil
                end
                return answers, K("tutorial.spot.answer")
            end
        elseif kind == "Property" then
            if UiBus.get("TabletOpen") then
                -- inside the tablet: the first green BUILD button that is really on screen
                local tablet = playerGui and playerGui:FindFirstChild("PropertyTablet")
                local hammer = "\u{1F528}"
                if tablet and tablet.Enabled then
                    -- (a build button that can be paid for carries TutorialBuy = true, see ShopKit;
                    -- the old look is still accepted: hammer text in green)
                    for _, button in tablet:GetDescendants() do
                        if button:IsA("TextButton") and onScreen(button) then
                            local green = button.TextColor3
                            if button:GetAttribute("TutorialBuy") == true
                                or (string.sub(button.Text, 1, #hammer) == hammer and green.G > green.R and green.G > 0.6) then
                                return button, K("tutorial.spot.build")
                            end
                        end
                    end
                    -- nothing to build on this tab: point at the Decor tab
                    local tab = tablet:FindFirstChild("Tab_Decor", true)
                    if tab and onScreen(tab) and tab.TextColor3 ~= Color3.fromRGB(18, 20, 26) and tab:GetAttribute("Selected") ~= true then
                        return tab, K("tutorial.spot.store")
                    end
                end
                return nil
            end
            if UiBus.get("PhoneOpen") or UiBus.get("UpgradesOpen") or UiBus.get("CarsOpen") then
                return nil
            end
            local hud = playerGui and playerGui:FindFirstChild("Hud")
            local button = hud and hud:FindFirstChild("SideButton_Property", true)
            if button and button.Visible and button.AbsoluteSize.X > 0 then
                return button, K("tutorial.spot.store")
            end
        elseif kind == "Store" or kind == "Cars" then
            if UiBus.get(if kind == "Cars" then "CarsOpen" else "UpgradesOpen") then
                -- inside the Upgrades / Cars window: point at the first green BUY button on screen
                local computer = playerGui and playerGui:FindFirstChild(if kind == "Cars" then "CarsMenu" else "UpgradesMenu")
                local wanted = L("shop.buy")
                local screen = Workspace.CurrentCamera.ViewportSize
                if computer and computer.Enabled then
                    for _, button in computer:GetDescendants() do
                        -- a price button that can be paid for carries TutorialBuy = true (ShopKit);
                        -- the old look is still accepted: "Buy ..." in green text
                        if button:IsA("TextButton") and onScreen(button)
                            and button.AbsolutePosition.Y > 0
                            and button.AbsolutePosition.Y + button.AbsoluteSize.Y < screen.Y - 20 then
                            local green = button.TextColor3
                            if button:GetAttribute("TutorialBuy") == true
                                or (string.sub(button.Text, 1, #wanted) == wanted and green.G > green.R and green.G > 0.6) then
                                return button, K("tutorial.spot.buy")
                            end
                        end
                    end
                end
                return nil
            end
            if UiBus.get("PhoneOpen") then
                return nil
            end
            local hud = playerGui and playerGui:FindFirstChild("Hud")
            local button = hud and hud:FindFirstChild("SideButton_" .. kind, true)
            if button and button.Visible then
                return button, K("tutorial.spot.store")
            end
        end
        return nil
    end

    local spotT = 0
    RunService.RenderStepped:Connect(FrameBudget.wrap("TutorialSpot", function(dt)
        local target, token = spotTarget()
        if not target then
            spotGui.Enabled = false
            return
        end
        spotT += dt
        -- The spotlight layer covers the whole screen, a phone's notch and corners too
        -- (ScreenInsets None), so it starts left of / above where the target's coordinates
        -- start: measure the target from the layer's own corner.
        local origin, screen = spotGui.AbsolutePosition, spotGui.AbsoluteSize
        if screen.X <= 0 then
            -- not laid out yet: AbsolutePosition is measured below the top bar
            origin, screen = -GuiService:GetGuiInset(), Workspace.CurrentCamera.ViewportSize
        end
        local pos, size = target.AbsolutePosition - origin, target.AbsoluteSize
        local pad = 8
        -- whole pixels: with fractions the four shades left a hairline gap between them, and the
        -- undimmed world showed through it as a thin bright line across the screen
        local x0, y0 = math.floor(pos.X - pad), math.floor(pos.Y - pad)
        local x1, y1 = math.ceil(pos.X + size.X + pad), math.ceil(pos.Y + size.Y + pad)
        shades[1].Position, shades[1].Size = UDim2.fromOffset(0, 0), UDim2.fromOffset(screen.X, math.max(y0, 0))
        shades[2].Position, shades[2].Size = UDim2.fromOffset(0, y1), UDim2.fromOffset(screen.X, math.max(screen.Y - y1, 0))
        shades[3].Position, shades[3].Size = UDim2.fromOffset(0, y0), UDim2.fromOffset(math.max(x0, 0), y1 - y0)
        shades[4].Position, shades[4].Size = UDim2.fromOffset(x1, y0), UDim2.fromOffset(math.max(screen.X - x1, 0), y1 - y0)
        ring.Position, ring.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
        ringStroke.Transparency = 0.15 + (math.sin(spotT * 6) + 1) * 0.2
        local bounce = math.sin(spotT * 7) * 8
        -- from the side when there is room: a finger above a buy button sat right on the card's
        -- name (Property tablet, Upgrades), so pointing down is only the last resort
        local width = pointer.Size.X.Offset
        if x1 > screen.X * 0.6 or x0 >= width + 6 then
            pointerArrow.Text = "\u{1F449}"
            -- (never off the screen's left edge: a wide target on a phone)
            pointer.Position = UDim2.fromOffset(math.max(x0 - width - 6, 4) + bounce, (y0 + y1) / 2 - 40)
        elseif screen.X - x1 >= width + 6 then
            pointerArrow.Text = "\u{1F448}"
            pointer.Position = UDim2.fromOffset(x1 + 6 - bounce, (y0 + y1) / 2 - 40)
        else
            pointerArrow.Text = "\u{1F447}"
            pointer.Position = UDim2.fromOffset((x0 + x1) / 2 - 85, y0 - 122 + bounce)
        end
        if token then
            Locale.bind(pointerText, "Text", token)
        else
            pointerText.Text = ""
        end
        spotGui.Enabled = true
    end))

    -- The level-up banner uses the same spot: step aside while it shows.
    task.spawn(function()
        local hud = player.PlayerGui:WaitForChild("Hud", 30)
        local levelUp = hud and hud:FindFirstChild("LevelUp", true)
        if levelUp then
            -- the level-up card sits in the top-right corner now: the guide stays visible
            local _ = levelUp
        end
    end)

    -- On phones and tablets the card is smaller and the skip text shorter.
    if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
        bodyLabel.TextSize = 13
    end
end

return TutorialController
