--!nonstrict
--[[
    OfficePadController - building the office the tycoon way: glowing pads on the office
    floor. Walk onto a pad and it builds:
      * a green DESK pad where the next workstation fits (price on the pad)
      * a blue HIRE pad (behind an empty desk, or by the door when only field jobs are free):
        hold E there and pick an Office warden (sits at the desk) or a Field warden (walks
        the streets in uniform, see StaffController)
      * 8 garage bay slots on the parking lot left of the office; hold E at the next free
        one to buy a garage bay (locked slots say from which level)
    Hired wardens are drawn at their desks typing, with "+$" popping up as they earn.
    Uses the same server calls as the tablet (HQAction "place", CompanyAction "quickHire").
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Ui = require(script.Parent.Parent:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = script.Parent.Parent:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))
local HQLabels = require(Util:WaitForChild("HQLabels"))

local L = Locale.get
local POP_SECONDS = 6 -- a desk warden's "+$" pops this often

local HOLD_SECONDS = 0.7
local PROMPT_HOLD_SECONDS = 0.8
local PAD_RADIUS = 2.6
local GARAGE_COLOR = Color3.fromRGB(255, 150, 50)

local OfficePadController = {}

local folder, workersFolder, slotFolder
local pads = {} -- [key] = pad
local workers = {} -- [deskId] = worker
local slotMarks = {} -- [slotIndex] = { Model, Label, Parts }

local function part(parent, name, size, cframe, color, material, transparency)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.CFrame = cframe
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Transparency = transparency or 0
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Parent = parent
    return p
end

local function desks(hq)
    local list = {}
    for _, item in hq.Items do
        if item.Item == "Workstation" then
            table.insert(list, item)
        end
    end
    table.sort(list, function(a, b)
        return a.Id < b.Id
    end)
    return list
end

local PlotLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlotLayout"))

-- Everything is drawn on the plot of the office this player builds in (HQ Park): worked
-- out in the canonical office space, then carried onto the plot (it may be turned).
local function onPlot(cframe)
    return PlotLayout.myToWorld(cframe)
end

local function deskCFrame(item)
    return onPlot(HQLayout.worldCFrame(item.Item, item.X, item.Z, item.R, HQLayout.floorOf(item)) + Vector3.new(0, 0.12, 0))
end

-- The first place a new desk fits, back of the office first.
local function freeDeskSpot(hq, level)
    local bounds = HQLayout.bounds(HQLayout.stageFor(level))
    for z = bounds.MinZ, bounds.MaxZ do
        for x = bounds.MinX, bounds.MaxX do
            if HQLayout.canPlace(hq, level, "Workstation", x, z, 0) then
                -- keep a walkway: only every other column start
                return x, z
            end
        end
    end
    return nil
end

-- Pads ---------------------------------------------------------------------------------

local function makePad(key, position, color, icon, title, price)
    local pad = pads[key]
    if not pad then
        local model = Instance.new("Model")
        model.Name = "Pad_" .. key
        local base = part(model, "Base", Vector3.new(0.2, PAD_RADIUS * 2, PAD_RADIUS * 2), CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, 0.35)
        base.Shape = Enum.PartType.Cylinder
        local fill = part(model, "Fill", Vector3.new(0.24, 0.1, 0.1), base.CFrame, Color3.new(1, 1, 1), Enum.Material.Neon, 0.2)
        fill.Shape = Enum.PartType.Cylinder
        local ring = part(model, "Ring", Vector3.new(0.1, PAD_RADIUS * 2 + 0.6, PAD_RADIUS * 2 + 0.6), base.CFrame * CFrame.new(-0.02, 0, 0), color, Enum.Material.Neon, 0.6)
        ring.Shape = Enum.PartType.Cylinder
        local light = Instance.new("PointLight")
        light.Color = color
        light.Range = 10
        light.Brightness = 1.2
        light.Parent = base
        local gui = Instance.new("BillboardGui")
        gui.Size = UDim2.fromOffset(220, 90)
        gui.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
        gui.AlwaysOnTop = true
        gui.MaxDistance = 90
        gui.LightInfluence = 0
        gui.Adornee = base
        gui.Parent = base
        HQLabels.add(gui)
        local iconLabel = Instance.new("TextLabel")
        iconLabel.BackgroundTransparency = 1
        iconLabel.Size = UDim2.new(1, 0, 0, 34)
        iconLabel.Font = Enum.Font.GothamBlack
        iconLabel.TextScaled = true
        iconLabel.Text = icon
        iconLabel.Parent = gui
        local titleLabel = Instance.new("TextLabel")
        titleLabel.Name = "Title"
        titleLabel.BackgroundTransparency = 1
        titleLabel.Position = UDim2.fromOffset(0, 34)
        titleLabel.Size = UDim2.new(1, 0, 0, 26)
        titleLabel.Font = Enum.Font.GothamBlack
        titleLabel.TextScaled = true
        titleLabel.TextColor3 = Color3.new(1, 1, 1)
        titleLabel.TextStrokeTransparency = 0.3
        titleLabel.Parent = gui
        local priceLabel = Instance.new("TextLabel")
        priceLabel.Name = "Price"
        priceLabel.BackgroundTransparency = 1
        priceLabel.Position = UDim2.fromOffset(0, 60)
        priceLabel.Size = UDim2.new(1, 0, 0, 28)
        priceLabel.Font = Enum.Font.GothamBlack
        priceLabel.TextScaled = true
        priceLabel.TextColor3 = Color3.fromRGB(255, 214, 60)
        priceLabel.TextStrokeTransparency = 0.3
        priceLabel.Parent = gui
        model.Parent = folder
        pad = { Model = model, Base = base, Fill = fill, Ring = ring, Title = titleLabel, Price = priceLabel, Hold = 0, Position = position }
        pads[key] = pad
    end
    pad.Seen = true
    pad.Position = position
    pad.Model:PivotTo(CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)))
    pad.Title.Text = title
    pad.PriceValue = price
    pad.Price.Text = if price and price > 0 then Format.money(price) else L("office.free")
    return pad
end

local busy = false
local trigger

-- Hold-E pads: a ProximityPrompt instead of walking onto the pad, so nothing is bought or
-- hired by accident. actionKey is the text for keyboards ("Hold E to ..."), touchKey the
-- one for touch / gamepad.
local function addPrompt(pad, actionKey, touchKey)
    local keyboard = UserInputService.KeyboardEnabled
    local text = L(if keyboard then actionKey else touchKey)
    local prompt = pad.Prompt
    if not prompt then
        prompt = Instance.new("ProximityPrompt")
        prompt.Name = "PadPrompt"
        prompt.HoldDuration = PROMPT_HOLD_SECONDS
        prompt.MaxActivationDistance = 9
        prompt.RequiresLineOfSight = false
        prompt.KeyboardKeyCode = Enum.KeyCode.E
        prompt.Parent = pad.Base
        prompt.PromptButtonHoldBegan:Connect(function()
            pad.Holding = true
        end)
        prompt.PromptButtonHoldEnded:Connect(function()
            pad.Holding = false
        end)
        prompt.Triggered:Connect(function()
            pad.Holding = false
            if pad.Choose then
                pad.Choose()
            else
                task.spawn(trigger, pad)
            end
        end)
        pad.Prompt = prompt
    end
    prompt.ActionText = text
    prompt.ObjectText = pad.Price.Text
    return prompt
end

function trigger(pad)
    if busy or not pad.Action then
        return
    end
    busy = true
    local ok, result = pcall(pad.Action)
    busy = false
    if ok and type(result) == "table" and result.ok then
        Sfx.play("Cash")
        Sfx.play("Success")
        -- little burst
        local burst = Instance.new("ParticleEmitter")
        burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        burst.Color = ColorSequence.new(Color3.fromRGB(255, 214, 60))
        burst.Speed = NumberRange.new(10, 18)
        burst.SpreadAngle = Vector2.new(60, 60)
        burst.Lifetime = NumberRange.new(0.6, 1)
        burst.Size = NumberSequence.new(0.6, 0)
        burst.Parent = pad.Base
        burst:Emit(40)
    else
        Sfx.play("Error")
        local reason = ok and type(result) == "table" and result.reason
        if reason then
            Locale.bind(pad.Price, "Text", reason)
            pad.Price.TextColor3 = Color3.fromRGB(255, 110, 110)
            task.delay(2.5, function()
                pad.Price.TextColor3 = Color3.fromRGB(255, 214, 60)
                pad.Price.Text = if pad.PriceValue and pad.PriceValue > 0 then Format.money(pad.PriceValue) else L("office.free")
            end)
        end
    end
end

-- Hire chooser: Office or Field ----------------------------------------------------------

local chooser = nil -- { Gui, Cards = { [role] = { Count, Button, Note } }, Pad }

local function closeChooser()
    if chooser then
        chooser.Gui.Enabled = false
        chooser.Pad = nil
    end
end

local function buildChooser()
    local T = Ui.Theme
    local gui = Ui.new("ScreenGui", {
        Name = "HireChooser",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 30,
        Enabled = false,
        Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
    })
    local panel = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.55),
        Size = UDim2.fromOffset(560, 300),
        BackgroundColor3 = T.Background,
        BackgroundTransparency = 0.02,
        Parent = gui,
    })
    Ui.corner(panel, 22)
    Ui.stroke(panel, T.Accent, 2)
    local scale = Ui.new("UIScale", { Parent = panel })
    local camera = Workspace.CurrentCamera
    local function fit()
        scale.Scale = math.clamp(math.min((camera.ViewportSize.X - 24) / 560, (camera.ViewportSize.Y - 24) / 300), 0.5, 1.1)
    end
    camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    fit()
    Ui.text(panel, Locale.token("hire.title"), 22, {
        Position = UDim2.fromOffset(20, 14),
        Size = UDim2.new(1, -80, 0, 28),
        Font = Enum.Font.GothamBlack,
        TextWrapped = false,
    })
    local close = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 12),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = T.Tile,
        Font = Enum.Font.GothamBold,
        Text = "\u{D7}",
        TextSize = 22,
        TextColor3 = T.SubText,
        Parent = panel,
    })
    Ui.corner(close, 10)
    close.Activated:Connect(closeChooser)

    local cards = {}
    for index, role in { "Office", "Field" } do
        local card = Ui.new("Frame", {
            Position = UDim2.new((index - 1) * 0.5, if index == 1 then 18 else 6, 0, 56),
            Size = UDim2.new(0.5, -24, 1, -74),
            BackgroundColor3 = T.Card,
            Parent = panel,
        })
        Ui.corner(card, 16)
        Ui.stroke(card, T.CardStroke, 1.5)
        Ui.text(card, if role == "Office" then "\u{1F5A5}\u{FE0F}" else "\u{1F6B6}", 34, {
            Position = UDim2.fromOffset(0, 8),
            Size = UDim2.new(1, 0, 0, 40),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        Ui.text(card, Locale.token("hire." .. string.lower(role) .. ".title"), 17, {
            Position = UDim2.fromOffset(10, 50),
            Size = UDim2.new(1, -20, 0, 22),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        Ui.text(card, Locale.token("hire." .. string.lower(role) .. ".desc"), 12, {
            Position = UDim2.fromOffset(12, 74),
            Size = UDim2.new(1, -24, 0, 48),
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Top,
        })
        local count = Ui.text(card, "", 12, {
            Position = UDim2.fromOffset(10, 124),
            Size = UDim2.new(1, -20, 0, 16),
            Font = Enum.Font.GothamBold,
            TextColor3 = T.Muted,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        local button = Ui.new("TextButton", {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, -12),
            Size = UDim2.new(1, -24, 0, 42),
            BackgroundColor3 = T.GreenBg,
            Font = Enum.Font.GothamBlack,
            Text = "",
            TextSize = 15,
            TextColor3 = T.Green,
            Parent = card,
        })
        Ui.corner(button, 12)
        cards[role] = { Count = count, Button = button }
        button.Activated:Connect(function()
            local pad = chooser and chooser.Pad
            if not pad or not button:GetAttribute("Open") then
                Sfx.play("Error")
                return
            end
            closeChooser()
            pad.Action = function()
                local remote = Remotes.getFunction("CompanyAction")
                return remote:InvokeServer("quickHire", { role = role })
            end
            task.spawn(trigger, pad)
        end)
    end
    UserInputService.InputBegan:Connect(function(input)
        if gui.Enabled and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
            closeChooser()
        end
    end)
    chooser = { Gui = gui, Cards = cards }
end

-- info: { Office, Desks, Field, FieldCap, Level, Fee }
local function openChooser(pad, info)
    if not chooser then
        buildChooser()
    end
    local T = Ui.Theme
    local feeText = if info.Fee > 0 then Format.money(info.Fee) else L("office.free")
    for role, card in chooser.Cards do
        local used, max = if role == "Office" then info.Office else info.Field, if role == "Office" then info.Desks else info.FieldCap
        local open = used < max
        card.Count.Text = L("hire.slots", { n = used, max = max })
        local note
        if not open then
            if role == "Office" then
                note = L("hire.need_desk")
            else
                local nextLevel
                for _, step in Config.Progression.Capacity.Field do
                    if step.Count > max and not nextLevel then
                        nextLevel = step.Level
                    end
                end
                note = if nextLevel then L("hire.need_level", { level = nextLevel }) else L("build.full")
            end
        end
        card.Button.Text = if open then L("hire.button", { price = feeText }) else "\u{1F512} " .. note
        card.Button.BackgroundColor3 = if open then T.GreenBg else T.Tile
        card.Button.TextColor3 = if open then T.Green else T.Muted
        card.Button:SetAttribute("Open", open)
    end
    chooser.Pad = pad
    chooser.Gui.Enabled = true
    Sfx.play("Swipe")
end

-- Workers ------------------------------------------------------------------------------

local SKIN = { Color3.fromRGB(255, 204, 153), Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105), Color3.fromRGB(160, 110, 80), Color3.fromRGB(110, 74, 52) }

local function bodyPart(parent, name, size, color, material)
    return part(parent, name, size, CFrame.new(), color, material)
end

local function buildWorker(name)
    local model = Instance.new("Model")
    model.Name = "Worker_" .. name
    local skin = SKIN[math.random(#SKIN)]
    local navy = Color3.fromRGB(30, 40, 66)
    local p = {}
    p.Torso = bodyPart(model, "Torso", Vector3.new(2, 2, 1), navy)
    p.Vest = bodyPart(model, "Vest", Vector3.new(2.08, 1.7, 1.1), Color3.fromRGB(214, 236, 40), Enum.Material.Fabric)
    p.Head = bodyPart(model, "Head", Vector3.new(1.2, 1.2, 1.2), skin)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Head
    mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
    mesh.Parent = p.Head
    local face = Instance.new("Decal")
    face.Texture = "rbxasset://textures/face.png"
    face.Parent = p.Head
    p.Cap = bodyPart(model, "Cap", Vector3.new(1.05, 0.3, 1.1), navy, Enum.Material.Fabric)
    p.LArm = bodyPart(model, "LArm", Vector3.new(1, 2, 1), navy)
    p.RArm = bodyPart(model, "RArm", Vector3.new(1, 2, 1), navy)
    p.LThigh = bodyPart(model, "LThigh", Vector3.new(1, 1, 2), Color3.fromRGB(26, 28, 36))
    p.RThigh = bodyPart(model, "RThigh", Vector3.new(1, 1, 2), Color3.fromRGB(26, 28, 36))
    p.LShin = bodyPart(model, "LShin", Vector3.new(1, 1.6, 1), Color3.fromRGB(26, 28, 36))
    p.RShin = bodyPart(model, "RShin", Vector3.new(1, 1.6, 1), Color3.fromRGB(26, 28, 36))
    local tag = Instance.new("BillboardGui")
    tag.Size = UDim2.fromOffset(160, 40)
    tag.StudsOffset = Vector3.new(0, 2.4, 0)
    tag.MaxDistance = 60
    tag.Adornee = p.Head
    tag.Parent = p.Head
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.new(1, 0, 0.55, 0)
    label.Font = Enum.Font.GothamBold
    label.TextScaled = true
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.4
    label.Text = name
    label.Parent = tag
    local role = label:Clone()
    role.Position = UDim2.fromScale(0, 0.55)
    role.Size = UDim2.new(1, 0, 0.45, 0)
    role.TextColor3 = Color3.fromRGB(255, 214, 60)
    role.Text = L("office.worker_role")
    role.Parent = tag
    return model, p
end

-- Seated pose at a desk; t animates typing.
-- Collects the pose into parts/cframes; the caller moves every worker with one BulkMoveTo
-- (one engine call per frame instead of 12 property writes per worker).
local function poseWorker(p, seat, t, parts, cframes)
    -- seat: CFrame on the chair seat, facing the desk
    local function put(part, cframe)
        if part then
            table.insert(parts, part)
            table.insert(cframes, cframe)
        end
    end
    local hip = seat * CFrame.new(0, 0.5, 0)
    local breathe = math.sin(t * 1.6) * 0.03
    local head = hip * CFrame.new(0, 2.6 + breathe, 0.1) * CFrame.Angles(math.rad(-8 + math.sin(t * 0.7) * 4), math.rad(math.sin(t * 0.4) * 10), 0)
    put(p.Torso, hip * CFrame.new(0, 1 + breathe, 0.1))
    put(p.Vest, hip * CFrame.new(0, 1.1 + breathe, 0.1))
    put(p.Head, head)
    put(p.Cap, head * CFrame.new(0, 0.62, 0))
    put(p.LThigh, hip * CFrame.new(-0.5, 0, -0.9))
    put(p.RThigh, hip * CFrame.new(0.5, 0, -0.9))
    put(p.LShin, hip * CFrame.new(-0.5, -0.8, -1.7))
    put(p.RShin, hip * CFrame.new(0.5, -0.8, -1.7))
    local tapL = math.sin(t * 14) * 0.12
    local tapR = math.sin(t * 14 + 1.7) * 0.12
    put(p.LArm, hip * CFrame.new(-1.3, 1.6, -0.6) * CFrame.Angles(math.rad(-75), math.rad(12), 0) * CFrame.new(0, -0.7 + tapL, 0))
    put(p.RArm, hip * CFrame.new(1.3, 1.6, -0.6) * CFrame.Angles(math.rad(-75), math.rad(-12), 0) * CFrame.new(0, -0.7 + tapR, 0))
end
local poseParts, poseFrames = {}, {}

local function popMoney(worker, amount)
    local gui = Instance.new("BillboardGui")
    gui.Size = UDim2.fromOffset(120, 36)
    gui.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
    gui.AlwaysOnTop = true
    gui.MaxDistance = 70
    gui.Adornee = worker.Parts.Head
    gui.Parent = workersFolder
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(80, 230, 120)
    label.TextStrokeTransparency = 0.2
    label.Text = "+" .. Format.money(amount)
    label.Parent = gui
    TweenService:Create(gui, TweenInfo.new(1.6, Enum.EasingStyle.Quad), { StudsOffsetWorldSpace = Vector3.new(0, 7, 0) }):Play()
    TweenService:Create(label, TweenInfo.new(1.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
    task.delay(1.7, function()
        gui:Destroy()
    end)
end

-- Garage slots -------------------------------------------------------------------------

-- Level where the company may own one more garage bay than `owned`, or nil.
local function nextGarageLevel(owned)
    for _, step in Config.Progression.Capacity.Vehicles do
        if step.Count > owned then
            return step.Level
        end
    end
    return nil
end

local function slotMark(index)
    local mark = slotMarks[index]
    if mark then
        return mark
    end
    local slot = HQCatalog.GarageSlots[index]
    local item = HQCatalog.Items.GarageBay
    local cf = onPlot(HQLayout.worldCFrame("GarageBay", slot.X, slot.Z, slot.R) + Vector3.new(0, 0.14, 0))
    local hx, hz = item.W * HQCatalog.CellSize / 2 - 0.2, item.D * HQCatalog.CellSize / 2 - 0.2
    local model = Instance.new("Model")
    model.Name = "GarageSlot" .. index
    local lines = {}
    -- three sides painted, the open end (local -Z) faces the office
    for _, spec in {
        { Vector3.new(0.35, 0.06, hz * 2), Vector3.new(-hx, 0, 0) },
        { Vector3.new(0.35, 0.06, hz * 2), Vector3.new(hx, 0, 0) },
        { Vector3.new(hx * 2 + 0.35, 0.06, 0.35), Vector3.new(0, 0, hz) },
    } do
        table.insert(lines, part(model, "Line", spec[1], cf * CFrame.new(spec[2]), GARAGE_COLOR, Enum.Material.Neon, 0.35))
    end
    local floor = part(model, "Floor", Vector3.new(hx * 2, 0.04, hz * 2), cf, GARAGE_COLOR, Enum.Material.SmoothPlastic, 0.85)
    local gui = Instance.new("BillboardGui")
    gui.Size = UDim2.fromScale(11, 1.8) -- in studs, so it shrinks with distance
    gui.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
    gui.MaxDistance = 70
    gui.LightInfluence = 0
    gui.Adornee = floor
    gui.Parent = floor
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0.35
    label.Parent = gui
    model.Parent = slotFolder
    mark = { Model = model, Label = label, Lines = lines, Floor = floor, CFrame = cf, HalfX = hx, HalfZ = hz }
    slotMarks[index] = mark
    return mark
end

local function syncGarage(hq, level)
    local item = HQCatalog.Items.GarageBay
    local taken = HQLayout.slotsTaken(hq)
    local owned = HQLayout.count(hq, "GarageBay")
    local max = HQLayout.maxCount("GarageBay", level)
    local nextFree = HQLayout.freeSlot(hq)
    local canBuy = level >= item.UnlockLevel and owned < max
    for index in HQCatalog.GarageSlots do
        local mark = slotMark(index)
        local isTaken = taken[index] ~= nil
        for _, line in mark.Lines do
            line.Transparency = if isTaken then 1 elseif canBuy and index == nextFree then 0.1 else 0.55
        end
        mark.Floor.Transparency = if isTaken then 1 else 0.88
        -- one label for the lot, not eight: on the middle slot while garages are locked,
        -- else on the first free slot when no more can be bought yet
        local labelHere = if level < item.UnlockLevel then index == 4 else (not canBuy and index == nextFree)
        HQLabels.want(mark.Label.Parent, labelHere and not isTaken)
        if level < item.UnlockLevel then
            mark.Label.Text = "\u{1F512} " .. L("office.garage_locked", { level = item.UnlockLevel })
            mark.Label.TextColor3 = Color3.fromRGB(200, 205, 215)
        elseif not canBuy then
            local unlock = nextGarageLevel(owned)
            mark.Label.Text = if unlock then "\u{1F512} " .. L("office.garage_more", { level = unlock }) else "\u{1F512}"
            mark.Label.TextColor3 = Color3.fromRGB(200, 205, 215)
        else
            mark.Label.Text = L("hq.item.GarageBay")
            mark.Label.TextColor3 = GARAGE_COLOR
        end
    end
    -- the pad stands at the open end of the next free slot, where the warden walks up
    if canBuy and nextFree then
        local mark = slotMark(nextFree)
        local position = (mark.CFrame * CFrame.new(0, 0, -mark.HalfZ + 2.8)).Position
        local pad = makePad("Garage", position + Vector3.new(0, 0.1, 0), GARAGE_COLOR, "\u{1F697}", L("hq.item.GarageBay"), HQLayout.cost("GarageBay", owned))
        pad.Action = function()
            local remote = Remotes.getFunction("HQAction")
            return remote:InvokeServer("autoPlace", { item = "GarageBay" })
        end
        addPrompt(pad, "office.hold_garage", "office.hold_garage_touch")
    end
end

-- Sync ---------------------------------------------------------------------------------

local function sync()
    local view = ClientState.get("HQView")
    local hq, level, company = ClientState.get("HQ"), (view and view.Level) or ClientState.get("Level"), ClientState.get("Company")
    if not hq or not level then
        return
    end
    for _, pad in pads do
        pad.Seen = false
    end
    local deskList = desks(hq)
    -- only office wardens sit at desks; field wardens walk the streets (StaffController)
    local staff, fieldCount = {}, 0
    for _, member in company and company.Staff or {} do
        if member.Role == "Field" then
            fieldCount += 1
        else
            table.insert(staff, member)
        end
    end
    local fieldCap = Progression.capacity("Field", level)
    local maxDesks = HQLayout.maxCount("Workstation", level)

    -- desk pad
    if #deskList < maxDesks then
        local x, z, r, f = HQLayout.autoSpot(hq, level, "Workstation")
        if x then
            local cf = onPlot(HQLayout.worldCFrame("Workstation", x, z, r, f))
            local cost = HQLayout.cost("Workstation", #deskList)
            local pad = makePad("Desk", cf.Position + Vector3.new(0, 0.2, 0), Color3.fromRGB(70, 220, 120), "\u{1F5A5}\u{FE0F}", L("office.pad_desk"), cost)
            pad.Action = function()
                local remote = Remotes.getFunction("HQAction")
                local ok, result = remote:InvokeServer("autoPlace", { item = "Workstation" })
                -- the desk appears right where the player stands on the pad: step out of it
                -- once it is drawn
                local Unstuck = require(script.Parent:WaitForChild("UnstuckController"))
                for _, delay in { 0.25, 0.8 } do
                    task.delay(delay, Unstuck.free)
                end
                return ok, result
            end
        end
    end
    -- hire pad: behind the first empty desk, or by the front door when only field jobs are open
    -- (the first desk comes from the tutorial, so nobody is hired before there is a desk)
    local officeOpen = #staff < #deskList
    local fieldOpen = fieldCount < fieldCap and #deskList > 0
    local owned = #staff + fieldCount
    local fee = if owned == 0 then 0 else Progression.hireFee(1, owned) -- the first one is free
    -- No questions: the pad behind an empty desk hires an office warden for that desk, the
    -- pad by the front door hires a field warden for the streets.
    if officeOpen then
        local cf = deskCFrame(deskList[#staff + 1]) * CFrame.new(0, 0, -4.6)
        local position = Vector3.new(cf.Position.X, cf.Position.Y + 0.08, cf.Position.Z)
        local pad = makePad("Hire", position, Color3.fromRGB(80, 160, 255), "\u{1F9D1}\u{200D}\u{1F4BC}", L("office.pad_hire_office"), fee)
        pad.Choose = nil
        pad.Action = function()
            return Remotes.getFunction("CompanyAction"):InvokeServer("quickHire", { role = "Office" })
        end
        addPrompt(pad, "office.hold_hire", "office.hold_hire_touch")
    end
    if fieldOpen then
        local depth = HQCatalog.Stages[HQLayout.stageFor(level)].Depth
        -- out on the open forecourt on the other side of the path from uncle's safe (Secrets,
        -- x 12) and Sgt. Max (AssistantController DOOR_X), clear of the junk by the wall
        local position = PlotLayout.myPoint(Vector3.new(-16, 0.2, -depth - 13))
        local pad = makePad("HireField", position, Color3.fromRGB(255, 160, 60), "\u{1F46E}", L("office.pad_hire_field"), if officeOpen then Progression.hireFee(1, math.max(owned, 1)) else fee)
        pad.Choose = nil
        pad.Action = function()
            return Remotes.getFunction("CompanyAction"):InvokeServer("quickHire", { role = "Field" })
        end
        addPrompt(pad, "office.hold_hire", "office.hold_hire_touch")
    end
    if chooser and chooser.Pad and not (officeOpen or fieldOpen) then
        closeChooser()
    end
    syncGarage(hq, level)
    for key, pad in pads do
        if not pad.Seen then
            pad.Model:Destroy()
            pads[key] = nil
        end
    end

    -- workers at desks
    local wanted, members = {}, {}
    for index, desk in deskList do
        local member = staff[index]
        if member then
            wanted[desk.Id] = member.Name
            members[desk.Id] = member
        end
    end
    for deskId, worker in workers do
        if wanted[deskId] ~= worker.Name then
            worker.Model:Destroy()
            workers[deskId] = nil
        end
    end
    for _, desk in deskList do
        local name = wanted[desk.Id]
        if name and not workers[desk.Id] then
            local model, parts = buildWorker(name)
            model.Parent = workersFolder
            -- chair seat is at (0, 1.95, -1.6) in the desk's space; the worker faces +Z
            local seat = deskCFrame(desk) * CFrame.new(0, 1.95, -1.6) * CFrame.Angles(0, math.pi, 0)
            workers[desk.Id] = { Model = model, Parts = parts, Name = name, Seat = seat, Phase = math.random() * 10, NextPop = os.clock() + math.random() * 5, Owed = 0 }
        elseif workers[desk.Id] then
            workers[desk.Id].Seat = deskCFrame(desk) * CFrame.new(0, 1.95, -1.6) * CFrame.Angles(0, math.pi, 0)
        end
        if workers[desk.Id] then
            -- this warden's own earnings per second after wages (CompanyService.summary)
            workers[desk.Id].Rate = members[desk.Id].Rate or 0
        end
    end
end

function OfficePadController.start()
    local player = Players.LocalPlayer
    folder = Instance.new("Folder")
    folder.Name = "OfficePads"
    folder.Parent = Workspace
    workersFolder = Instance.new("Folder")
    workersFolder.Name = "OfficeWorkers"
    workersFolder.Parent = Workspace
    slotFolder = Instance.new("Folder")
    slotFolder.Name = "GarageSlots"
    slotFolder.Parent = Workspace
    for _, key in { "HQ", "HQView", "Level", "Company" } do
        ClientState.observe(key, sync)
    end
    -- joining / leaving a party as co-owner moves everything to the other office
    player:GetAttributeChangedSignal("HQPlot"):Connect(function()
        for _, mark in slotMarks do
            mark.Model:Destroy()
        end
        table.clear(slotMarks)
        for _, worker in workers do
            worker.Model:Destroy()
        end
        table.clear(workers)
        sync()
    end)

    local t = 0
    RunService.Heartbeat:Connect(FrameBudget.wrap("OfficePad", function(dt)
        t += dt
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        for _, pad in pads do
            -- pulse
            pad.Ring.Transparency = 0.45 + math.sin(t * 4) * 0.2
            local standing = root and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(pad.Position.X, 0, pad.Position.Z)).Magnitude < PAD_RADIUS
                and math.abs(root.Position.Y - pad.Position.Y) < 6
            if pad.Prompt then
                -- hold-E pad: the fill only shows the prompt being held
                pad.Hold = if pad.Holding then math.min(pad.Hold + dt, PROMPT_HOLD_SECONDS) else math.max(pad.Hold - dt * 3, 0)
                local fill = pad.Hold / PROMPT_HOLD_SECONDS * PAD_RADIUS * 2
                pad.Fill.Size = Vector3.new(0.24, math.max(fill, 0.1), math.max(fill, 0.1))
                pad.Fill.CFrame = pad.Base.CFrame * CFrame.new(0.03, 0, 0)
                continue
            end
            if standing and not busy then
                pad.Hold = math.min(pad.Hold + dt, HOLD_SECONDS)
                if pad.Hold >= HOLD_SECONDS and not pad.Fired then
                    pad.Fired = true
                    task.spawn(trigger, pad)
                end
            else
                pad.Hold = math.max(pad.Hold - dt * 2, 0)
                if not standing then
                    pad.Fired = false
                end
            end
            local fill = pad.Hold / HOLD_SECONDS * PAD_RADIUS * 2
            pad.Fill.Size = Vector3.new(0.24, math.max(fill, 0.1), math.max(fill, 0.1))
            pad.Fill.CFrame = pad.Base.CFrame * CFrame.new(0.03, 0, 0)
        end
        -- workers type; each one's money pops at the rate that warden earns (the same
        -- per-warden Rate the field wardens' pops use, so the two compare honestly)
        table.clear(poseParts)
        table.clear(poseFrames)
        local camera = Workspace.CurrentCamera
        local eye = camera and camera.CFrame.Position
        for _, worker in workers do
            if eye and (eye - worker.Seat.Position).Magnitude < 160 then
                poseWorker(worker.Parts, worker.Seat, t + worker.Phase, poseParts, poseFrames)
                if os.clock() >= worker.NextPop and (worker.Rate or 0) > 0 then
                    worker.NextPop = os.clock() + POP_SECONDS
                    -- the cents left over carry to the next pop, so the sum stays true
                    worker.Owed += worker.Rate * POP_SECONDS
                    local amount = math.floor(worker.Owed)
                    if amount >= 1 then
                        worker.Owed -= amount
                        popMoney(worker, amount)
                    end
                end
            end
        end
        if #poseParts > 0 then
            Workspace:BulkMoveTo(poseParts, poseFrames, Enum.BulkMoveMode.FireCFrameChanged)
        end
    end))
end

return OfficePadController
