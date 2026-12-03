--!nonstrict
--[[
    RepairController - the toolbox by the uncle's office door (Shared/Onboarding).

    Guide step Repair: a toolbox and a ladder stand by the front door of the run-down office,
    outlined in yellow (the guide's arrow points here too). Hold E at the toolbox: the server
    (TutorialService RepairSign) takes Config.Intro.RepairCost and moves the guide on, the
    office is drawn again with the new company sign, and this controller celebrates it -
    sparkles and a flash on the new sign, a sound, and a short "Open for business!" banner.

    After that the toolbox stays while there is an office repair to buy (Config.Intro.Fixups:
    the junk, the boards, the stains, the grime; the guide's Fixup step is the first one).
    Its prompt names the repair and the price; buying it clears that piece of the mess at
    once, with sparkles and a banner. Gone once everything is fixed (or at level 10).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local Locale = require(Shared:WaitForChild("Locale"))
local Onboarding = require(Shared:WaitForChild("Onboarding"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Util = Client:WaitForChild("Util")
local Banner = require(Util:WaitForChild("Banner"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token

local YELLOW = Color3.fromRGB(255, 204, 0)

local RepairController = {}

local kit = nil -- the toolbox model while the Repair step is on
local busy = false

local function tween(object, seconds, goal, style)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

local function piece(parent, name, size, cframe, color, material, shape)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    if shape then
        part.Shape = shape
    end
    part.Parent = parent
    return part
end

-- Toolbox on the pavement and a ladder against the wall under the broken sign. Built in
-- the canonical office position, then carried onto the plot.
local function buildKit(level, fixup)
    local model = Instance.new("Model")
    model.Name = "RepairKit"
    local origin = Onboarding.kitPoint(level)
    local base = CFrame.new(origin)
    local RED = Color3.fromRGB(200, 46, 40)
    local METAL = Color3.fromRGB(150, 156, 166)
    local box = piece(model, "Toolbox", Vector3.new(2.6, 1.3, 1.3), base * CFrame.new(0, 0.65, 0) * CFrame.Angles(0, math.rad(12), 0), RED, Enum.Material.Metal)
    piece(model, "Lid", Vector3.new(2.7, 0.2, 1.4), box.CFrame * CFrame.new(0, 0.7, 0), RED:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Metal)
    piece(model, "Handle", Vector3.new(1.4, 0.2, 0.2), box.CFrame * CFrame.new(0, 1.15, 0), Color3.fromRGB(30, 30, 34), Enum.Material.Metal)
    -- paint tin (a cylinder's axis is X: turned upright)
    piece(model, "Paint", Vector3.new(1.2, 1.1, 1.1), base * CFrame.new(2, 0.6, 0.4) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(240, 240, 240), Enum.Material.Metal, Enum.PartType.Cylinder)
    -- ladder: two rails and rungs, leaning on the facade (front wall at z = -(kit z + 4))
    local wallZ = origin.Z + 4
    local foot = Vector3.new(origin.X + 2.5, 0, wallZ - 2.6)
    local top = Vector3.new(origin.X + 2.5, 11, wallZ - 0.5)
    local along = CFrame.lookAt((foot + top) / 2, top) * CFrame.Angles(math.rad(90), 0, 0)
    local length = (top - foot).Magnitude
    for _, side in { -0.8, 0.8 } do
        piece(model, "LadderRail", Vector3.new(0.25, length, 0.25), along * CFrame.new(side, 0, 0), METAL, Enum.Material.Metal)
    end
    for i = 1, 9 do
        piece(model, "LadderRung", Vector3.new(1.6, 0.18, 0.18), along * CFrame.new(0, -length / 2 + i * length / 10, 0), METAL, Enum.Material.Metal)
    end
    model.PrimaryPart = box
    -- onto the plot
    local transform = PlotLayout.myTransform()
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") then
            part.CFrame = transform * CFrame.new(HQCatalog.Origin) * part.CFrame
        end
    end
    local outline = Instance.new("Highlight")
    outline.Adornee = model
    outline.FillTransparency = 1
    outline.OutlineColor = YELLOW
    outline.DepthMode = Enum.HighlightDepthMode.Occluded
    outline.Parent = model
    -- the outline breathes so it is seen from the street
    TweenService:Create(outline, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { OutlineTransparency = 0.7 }):Play()

    local prompt = Instance.new("ProximityPrompt")
    prompt.KeyboardKeyCode = Enum.KeyCode.E
    prompt.HoldDuration = 0.6
    prompt.MaxActivationDistance = 12
    prompt.RequiresLineOfSight = false
    if fixup then
        Locale.bind(prompt, "ActionText", K("prompt.fixup", { name = K("fixup." .. fixup.Id) }))
        prompt.ObjectText = Format.money(fixup.Cost)
    else
        Locale.tagPrompt(prompt, "prompt.repair_sign")
        prompt.ObjectText = Format.money(Config.Intro.RepairCost)
    end
    prompt.Parent = box
    model.Parent = Workspace
    return model, prompt
end

local banner = Banner.show

-- Sparkles and a white flash on the new sign, then a short banner.
local function celebrate()
    Sfx.play("LevelUp")
    task.delay(0.15, function()
        Sfx.play("Cash")
    end)
    -- the office is drawn again with the real sign: wait for it
    local sign
    for _ = 1, 30 do
        local hq = Workspace:FindFirstChild("LocalHQ")
        local shell = hq and hq:FindFirstChild("Shell")
        sign = shell and shell:FindFirstChild("Sign")
        if sign then
            break
        end
        task.wait(0.1)
    end
    if sign then
        local flash = Instance.new("Highlight")
        flash.Adornee = sign
        flash.FillColor = Color3.new(1, 1, 1)
        flash.FillTransparency = 0
        flash.OutlineColor = YELLOW
        flash.Parent = sign
        tween(flash, 1.2, { FillTransparency = 1, OutlineTransparency = 1 }).Completed:Connect(function()
            flash:Destroy()
        end)
        local sparkles = Instance.new("ParticleEmitter")
        sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        sparkles.Color = ColorSequence.new(YELLOW, Color3.new(1, 1, 1))
        sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
        sparkles.Lifetime = NumberRange.new(0.8, 1.4)
        sparkles.Speed = NumberRange.new(6, 12)
        sparkles.SpreadAngle = Vector2.new(70, 70)
        sparkles.LightEmission = 1
        sparkles.Rate = 0
        sparkles.Parent = sign
        sparkles:Emit(70)
        task.delay(2, function()
            sparkles:Destroy()
        end)
    end
    banner(K("repair.done"), K("repair.done_sub"))
end

-- An office repair is done: sparkles where the mess was (by the door) and a banner.
local function celebrateFixup(fixupId, at)
    Sfx.play("LevelUp")
    task.delay(0.15, function()
        Sfx.play("Cash")
    end)
    local anchor = Instance.new("Part")
    anchor.Anchored = true
    anchor.CanCollide = false
    anchor.CanQuery = false
    anchor.CanTouch = false
    anchor.Transparency = 1
    anchor.Size = Vector3.new(14, 6, 2)
    anchor.CFrame = CFrame.new(at + Vector3.new(8, 4, 0))
    anchor.Parent = Workspace
    local sparkles = Instance.new("ParticleEmitter")
    sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    sparkles.Color = ColorSequence.new(YELLOW, Color3.new(1, 1, 1))
    sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
    sparkles.Lifetime = NumberRange.new(0.8, 1.4)
    sparkles.Speed = NumberRange.new(6, 12)
    sparkles.SpreadAngle = Vector2.new(80, 80)
    sparkles.LightEmission = 1
    sparkles.Rate = 0
    sparkles.Parent = anchor
    sparkles:Emit(90)
    task.delay(2.5, function()
        anchor:Destroy()
    end)
    banner(K("fixup.done", { name = K("fixup." .. fixupId) }), K("fixup.done_sub"))
end

local kitKey = nil -- what the toolbox offers now: "Sign", a fixup id, or nil

local function sync()
    local tutorial = ClientState.get("Tutorial")
    local level = ClientState.get("Level") or 1
    local own = PlotLayout.myPlot() == PlotLayout.ownPlot()
    local fixup = nil
    local wanted = nil
    if own and tutorial ~= nil and tutorial.Step == Onboarding.REPAIR_STEP then
        wanted = "Sign"
    elseif own and (tutorial == nil or tutorial.Step > Onboarding.REPAIR_STEP) then
        fixup = Onboarding.nextFixup(level, (ClientState.get("HQ") or {}).Fixups)
        wanted = fixup and fixup.Id
    end
    -- the office grows at some levels: the box moves with the door
    local key = wanted and (wanted .. ":" .. tostring(Onboarding.kitPoint(level)))
    if key == kitKey then
        return
    end
    kitKey = key
    if kit then
        kit:Destroy()
        kit = nil
        UiBus.set("RepairKit", nil)
    end
    if not wanted then
        return
    end
    local prompt
    kit, prompt = buildKit(level, fixup)
    UiBus.set("RepairKit", kit)
    local fixupId = fixup and fixup.Id
    prompt.Triggered:Connect(function()
        if busy then
            return
        end
        busy = true
        local remote = Remotes.getFunction("RepairSign")
        local at = kit and kit.PrimaryPart and kit.PrimaryPart.Position
        local ok, result = pcall(remote.InvokeServer, remote, fixupId)
        busy = false
        if ok and type(result) == "table" and result.ok then
            if fixupId then
                task.spawn(celebrateFixup, fixupId, at or Vector3.zero)
            else
                task.spawn(celebrate)
            end
        elseif ok and type(result) == "table" and result.reason then
            Sfx.play("Error")
            UiBus.call("Notify", result.reason, { Icon = "\u{1F527}", Tone = "bad" })
        end
    end)
end

function RepairController.start()
    PlotLayout.waitOwnPlot()
    for _, key in { "Tutorial", "Level", "HQ" } do
        ClientState.observe(key, sync)
    end
    Players.LocalPlayer:GetAttributeChangedSignal("HQPlot"):Connect(sync)
    sync()
end

return RepairController
