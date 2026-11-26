--!nonstrict
-- Camera: evidence photos. The viewfinder is a ViewportFrame with a copy of the car,
-- seen from the warden's direction. Each shot is validated by the server (distance).

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "Camera",
    Name = K("app.Camera.name"),
    Icon = "\u{1F4F7}",
    Color = Color3.fromRGB(62, 66, 76),
    Title = K("app.Camera.title"),
}

local function findCar(plate)
    local folder = Workspace:FindFirstChild("Violations")
    if not folder then
        return nil
    end
    for _, model in folder:GetChildren() do
        if model:GetAttribute("Plate") == plate then
            return model
        end
    end
    return nil
end

function App.build(page, ctx)
    local Ui, State, Config = ctx.Ui, ctx.State, ctx.Config
    local T = Ui.Theme
    local targets = Config.Phone.PhotoTargets
    local scroll = Ui.scroll(page)

    -- Viewfinder
    local finder = Ui.new("Frame", {
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 190),
        ClipsDescendants = true,
        LayoutOrder = 1,
        Parent = scroll,
    })
    Ui.corner(finder, 12)
    local viewport = Ui.new("ViewportFrame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(70, 88, 104),
        BorderSizePixel = 0,
        Ambient = Color3.fromRGB(170, 170, 170),
        LightColor = Color3.new(1, 1, 1),
        LightDirection = Vector3.new(-1, -1, -0.5),
        Parent = finder,
    })
    Ui.corner(viewport, 12)
    local viewCamera = Instance.new("Camera")
    viewCamera.FieldOfView = 50
    viewCamera.Parent = viewport
    viewport.CurrentCamera = viewCamera

    -- Corner brackets
    for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
        local position = UDim2.new(corner.X, if corner.X == 0 then 12 else -12, corner.Y, if corner.Y == 0 then 12 else -12)
        for _, size in { UDim2.fromOffset(20, 3), UDim2.fromOffset(3, 20) } do
            Ui.new("Frame", {
                AnchorPoint = corner,
                Position = position,
                Size = size,
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                ZIndex = 3,
                Parent = finder,
            })
        end
    end
    Ui.text(finder, "\u{25CF} REC", 10, {
        Position = UDim2.fromOffset(20, 18),
        Size = UDim2.fromOffset(60, 14),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Red,
        ZIndex = 3,
    })
    local countLabel = Ui.text(finder, "", 11, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -20, 0, 18),
        Size = UDim2.fromOffset(80, 14),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 3,
    })
    local targetLabel = Ui.text(finder, "", 11, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 20, 1, -16),
        Size = UDim2.new(1, -40, 0, 14),
        Font = Enum.Font.GothamBold,
        ZIndex = 3,
    })
    local noTarget = Ui.text(finder, "", 14, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -20, 0, 20),
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 3,
    })
    local finderFlash = Ui.new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 5,
        Parent = finder,
    })

    -- Shot list
    local listCard = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.text(listCard, K("camera.targets"), 10, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    local shotLabels = {}
    for index in targets do
        shotLabels[index] = Ui.text(listCard, "", 13, { LayoutOrder = index + 1 })
    end

    -- Shutter
    local shutterRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 70),
        LayoutOrder = 3,
        Parent = scroll,
    })
    local shutter = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(62, 62),
        BackgroundColor3 = Color3.new(1, 1, 1),
        AutoButtonColor = true,
        Text = "",
        Parent = shutterRow,
    })
    Ui.corner(shutter, 31)
    shutter:SetAttribute("PressSound", "None") -- the shutter sound plays only on success
    Ui.stroke(shutter, Color3.fromRGB(120, 120, 128), 4)

    local continueButton = Ui.button(scroll, K("camera.continue"), function()
        ctx.openApp("Ticket")
    end, {
        LayoutOrder = 4,
        BackgroundColor3 = T.GreenBg,
        TextColor3 = T.Green,
        TextSize = 13,
        Visible = false,
    })

    local shownPlate = nil
    local clone = nil

    local function updateView()
        local record = State.Record
        local car = record and findCar(record.Plate)
        if not car then
            if clone then
                clone:Destroy()
                clone, shownPlate = nil, nil
            end
            noTarget.Visible = true
            noTarget.Text = if record then L("camera.not_visible") else L("camera.no_target")
            return
        end
        noTarget.Visible = false
        if shownPlate ~= record.Plate then
            if clone then
                clone:Destroy()
            end
            clone = car:Clone()
            for _, descendant in clone:GetDescendants() do
                if descendant:IsA("ProximityPrompt") then
                    descendant:Destroy()
                end
            end
            clone.Parent = viewport
            shownPlate = record.Plate
        end
        local target = car:GetPivot().Position
        local eye = Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position or target + Vector3.new(0, 0, 20)
        local flat = Vector3.new(eye.X - target.X, 0, eye.Z - target.Z)
        if flat.Magnitude < 0.5 then
            flat = Vector3.new(0, 0, 1)
        end
        viewCamera.CFrame = CFrame.lookAt(target + flat.Unit * 17 + Vector3.new(0, 5, 0), target + Vector3.new(0, 1.5, 0))
    end

    local function refresh()
        local record = State.Record
        local photos = record and record.Photos or 0
        local required = record and record.RequiredPhotos or ctx.stat("RequiredPhotos")
        countLabel.Text = string.format("%d / %d", photos, required)
        targetLabel.Text = if record then record.Plate .. (if record.Distance >= 0 then "  \u{b7}  ~" .. record.Distance .. " m" else "") else ""
        for index, label in shotLabels do
            label.Visible = index <= required
            local done = photos >= index
            local isNext = photos + 1 == index
            label.Text = (if done then "\u{2713}  " elseif isNext then "\u{25B6}  " else "\u{25CB}  ")
                .. index .. ". " .. L("photo." .. targets[index])
            label.TextColor3 = if done then T.Green elseif isNext then T.Text else T.Muted
            label.Font = if isNext then Enum.Font.GothamBold else Enum.Font.Gotham
        end
        local complete = record ~= nil and photos >= required
        continueButton.Visible = complete and not record.Ticketed
        shutter.BackgroundColor3 = if record and not complete and not record.Ticketed
            then Color3.new(1, 1, 1)
            else Color3.fromRGB(90, 90, 96)
        updateView()
    end

    shutter.Activated:Connect(function()
        local record = State.Record
        if not record then
            ctx.toast(K("camera.select_first"), "warn")
            return
        end
        if record.Photos >= record.RequiredPhotos then
            ctx.toast(K("camera.all_taken"), "info")
            return
        end
        local result = State.photo()
        if result.ok then
            ctx.Sfx.play("Shutter")
            finderFlash.BackgroundTransparency = 0
            ctx.Anim.tween(finderFlash, 0.3, { BackgroundTransparency = 1 })
            ctx.flash()
            ctx.notify(
                K("camera.saved", { n = result.photos, max = record.RequiredPhotos }),
                "good", App.Name, "\u{1F4F7}", Color3.fromRGB(62, 66, 76), true
            )
        else
            ctx.toast(result.reason, "bad")
        end
    end)

    State.Changed:Connect(refresh)
    refresh()

    local loopId = 0
    return {
        onShow = function()
            refresh()
            State.refresh()
            loopId += 1
            local myId = loopId
            task.spawn(function()
                while myId == loopId and page.Visible and ctx.isOpen() do
                    updateView()
                    task.wait(0.25)
                end
            end)
        end,
    }
end

return App
