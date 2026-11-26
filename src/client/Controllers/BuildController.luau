--!nonstrict
--[[
    BuildController - the office build mode, opened from the computer (Office).

    The camera looks down into the building. Pick an item at the bottom, move the ghost and
    click (or press Place on touch) to buy and place it. Click something already placed to
    move, rotate or sell it. R rotates, X cancels. HQLayout decides what is allowed here and
    the server (HQService) checks the same rules again.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local HQFolder = Client:WaitForChild("HQ")
local HQModels = require(HQFolder:WaitForChild("HQModels"))
local HQRenderer = require(HQFolder:WaitForChild("HQRenderer"))
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))

local L, K = Locale.get, Locale.token
local T = Ui.Theme
local CELL = HQCatalog.CellSize
-- Build mode works in the canonical office space (HQCatalog.Origin, front towards -Z);
-- TRANSFORM carries it onto this player's plot (PlotLayout.myTransform, set in open).
local ORIGIN = HQCatalog.Origin
local TRANSFORM = CFrame.identity
local PlotLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlotLayout"))
local CAMERA_MARGIN = 1.35 -- room around the building for the panels
local HIDDEN_GUIS = { "WorkPhone", "Minimap" }
local GOOD, BAD = Color3.fromRGB(80, 220, 120), Color3.fromRGB(240, 80, 70)

local BuildController = {}

local isOpen = false
local gui, cardList, statusLabel, infoLabel, actionBar, placeButton, moveButton, rotateButton, sellButton, cancelButton
local tabButtons = {}
local category = HQCatalog.Categories[1].Id
local ghost = nil -- { ItemId, MoveId?, X, Z, R, Model, Plate }
local selectedId = nil
local highlight = nil
local connections = {}
local savedCamera = nil
local hiddenGuis = {}
local controls = nil
local busy = false

local function hq()
    return ClientState.get("HQ")
end

-- The office's level (the party owner's for a co-owner): it decides the building size.
local function level()
    local view = ClientState.get("HQView")
    return (view and view.Level) or ClientState.get("Level") or 1
end

local function placedItem(id)
    for _, item in hq().Items do
        if item.Id == id then
            return item
        end
    end
    return nil
end

-- text: string or Locale token
local function status(text, color)
    Locale.bind(statusLabel, "Text", text)
    statusLabel.TextColor3 = color or T.Text
end

local function itemName(itemId)
    return L("hq.item." .. itemId)
end

local function send(action, args)
    if busy then
        return { ok = false }
    end
    busy = true
    local remote = Remotes.getFunction("HQAction")
    local ok, result = pcall(remote.InvokeServer, remote, action, args)
    busy = false
    if not ok or type(result) ~= "table" then
        result = { ok = false, reason = K("reason.connection") }
    end
    if not result.ok then
        status(result.reason or "", BAD)
        Sfx.play("Error")
    end
    return result
end

-- Selection and ghost ------------------------------------------------------------------

local function refreshActions()
    local item = selectedId and placedItem(selectedId)
    placeButton.Visible = ghost ~= nil
    rotateButton.Visible = ghost ~= nil or item ~= nil
    cancelButton.Visible = ghost ~= nil or item ~= nil
    moveButton.Visible = ghost == nil and item ~= nil
    sellButton.Visible = ghost == nil and item ~= nil
    actionBar.Visible = cancelButton.Visible
    if item and not ghost then
        local definition = HQCatalog.Items[item.Item]
        sellButton.Text = L("common.sell_for", { amount = Format.money(HQLayout.sellPrice(item.Item, HQLayout.count(hq(), item.Item))) })
        status(itemName(item.Item) .. (if definition.Effects then "  \u{b7}  " .. L("hq.effect." .. item.Item) else ""))
    end
end

local function clearSelection()
    selectedId = nil
    if highlight then
        highlight:Destroy()
        highlight = nil
    end
end

local function clearGhost()
    if ghost then
        ghost.Model:Destroy()
        ghost.Plate:Destroy()
        local model = ghost.MoveId and HQRenderer.getModel(ghost.MoveId)
        if model then
            for _, part in model:GetDescendants() do
                if part:IsA("BasePart") then
                    part.LocalTransparencyModifier = 0
                end
            end
        end
        ghost = nil
    end
end

local function updateGhost()
    if not ghost then
        return
    end
    local cframe = TRANSFORM * HQLayout.worldCFrame(ghost.ItemId, ghost.X, ghost.Z, ghost.R)
    local w, d = HQLayout.footprint(ghost.ItemId, ghost.R)
    local fits, reason = HQLayout.canPlace(hq(), level(), ghost.ItemId, ghost.X, ghost.Z, ghost.R, ghost.MoveId)
    ghost.Fits = fits
    ghost.Model:PivotTo(cframe + Vector3.new(0, 0.15, 0))
    ghost.Plate.Size = Vector3.new(w * CELL, 0.1, d * CELL)
    ghost.Plate.CFrame = CFrame.new(cframe.Position + Vector3.new(0, 0.25, 0))
    ghost.Plate.Color = if fits then GOOD else BAD
    if fits then
        local name = itemName(ghost.ItemId)
        status(if ghost.MoveId
            then name
            else name .. "  \u{b7}  " .. Format.money(HQLayout.cost(ghost.ItemId, HQLayout.count(hq(), ghost.ItemId))))
    else
        status(reason, BAD)
    end
end

local function startGhost(itemId, moveId, x, z, r)
    clearGhost()
    clearSelection()
    local model = HQModels.build(itemId)
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") then
            part.CanCollide = false
            part.CanQuery = false
            part.Transparency = math.max(part.Transparency, 0.35)
        end
    end
    model.Parent = Workspace
    local plate = Instance.new("Part")
    plate.Anchored = true
    plate.CanCollide = false
    plate.CanQuery = false
    plate.Material = Enum.Material.Neon
    plate.Transparency = 0.45
    plate.Parent = Workspace
    ghost = { ItemId = itemId, MoveId = moveId, X = x, Z = z, R = r, Model = model, Plate = plate }
    local original = moveId and HQRenderer.getModel(moveId)
    if original then
        for _, part in original:GetDescendants() do
            if part:IsA("BasePart") then
                part.LocalTransparencyModifier = 0.8
            end
        end
    end
    updateGhost()
    refreshActions()
end

local function cancel()
    clearGhost()
    clearSelection()
    status(K("build.hint"))
    refreshActions()
end

local function rotate()
    if ghost then
        ghost.R = (ghost.R + 1) % 4
        updateGhost()
    elseif selectedId then
        local item = placedItem(selectedId)
        if item and send("move", { id = item.Id, x = item.X, z = item.Z, r = (item.R + 1) % 4 }).ok then
            Sfx.play("Click")
        end
    end
end

local function confirm()
    if not ghost or busy then
        return
    end
    if not ghost.Fits then
        Sfx.play("Error")
        return
    end
    local current = ghost
    if current.MoveId then
        if send("move", { id = current.MoveId, x = current.X, z = current.Z, r = current.R }).ok then
            Sfx.play("Select")
            cancel()
        end
    elseif send("place", { item = current.ItemId, x = current.X, z = current.Z, r = current.R }).ok then
        Sfx.play("Success")
        -- Keep the ghost so several can be placed in a row; the new state redraws the cards.
        if ghost == current then
            task.delay(0.2, updateGhost)
        end
    end
end

local function select(id)
    clearGhost()
    clearSelection()
    local model = HQRenderer.getModel(id)
    if not model then
        return
    end
    selectedId = id
    highlight = Instance.new("Highlight")
    highlight.FillColor = Color3.fromRGB(90, 170, 255)
    highlight.FillTransparency = 0.6
    highlight.Adornee = model
    highlight.Parent = gui
    Sfx.play("Select")
    refreshActions()
end

-- Pointer ------------------------------------------------------------------------------

local function pointerCell(position)
    local camera = Workspace.CurrentCamera
    local ray = camera:ScreenPointToRay(position.X, position.Y)
    if math.abs(ray.Direction.Y) < 0.01 then
        return nil
    end
    local point = ray.Origin + ray.Direction * ((ORIGIN.Y - ray.Origin.Y) / ray.Direction.Y)
    point = TRANSFORM:PointToObjectSpace(point) -- back into the canonical office space
    return (point.X - ORIGIN.X) / CELL, (ORIGIN.Z - point.Z) / CELL
end

-- The free spot closest to (x, z) within a few cells, so the ghost slides into place
-- instead of turning red when the pointer is a little off.
local SNAP_CELLS = 3
local function nearestFit(itemId, x, z, r, moveId)
    local state, lvl = hq(), level()
    if HQLayout.canPlace(state, lvl, itemId, x, z, r, moveId) then
        return x, z
    end
    for radius = 1, SNAP_CELLS do
        local best, bestDistance = nil, math.huge
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius then
                    local distance = dx * dx + dz * dz
                    if distance < bestDistance and HQLayout.canPlace(state, lvl, itemId, x + dx, z + dz, r, moveId) then
                        best, bestDistance = Vector2.new(x + dx, z + dz), distance
                    end
                end
            end
        end
        if best then
            return best.X, best.Y
        end
    end
    return x, z
end

-- The placed item under a screen point, or nil.
local function itemAt(position)
    local cx, cz = pointerCell(position)
    if not cx then
        return nil
    end
    for _, item in hq().Items do
        local w, d = HQLayout.footprint(item.Item, item.R)
        if cx >= item.X and cx < item.X + w and cz >= item.Z and cz < item.Z + d then
            return item
        end
    end
    return nil
end

local function moveGhost(position)
    local cx, cz = pointerCell(position)
    if ghost and cx then
        local w, d = HQLayout.footprint(ghost.ItemId, ghost.R)
        local x, z = nearestFit(ghost.ItemId, math.round(cx - w / 2), math.round(cz - d / 2), ghost.R, ghost.MoveId)
        if x ~= ghost.X or z ~= ghost.Z then
            ghost.X, ghost.Z = x, z
            updateGhost()
        end
    end
end

local function tap(position)
    local cx, cz = pointerCell(position)
    if not cx then
        return
    end
    for _, item in hq().Items do
        local w, d = HQLayout.footprint(item.Item, item.R)
        if cx >= item.X and cx < item.X + w and cz >= item.Z and cz < item.Z + d then
            select(item.Id)
            return
        end
    end
    cancel()
end

-- Panels -------------------------------------------------------------------------------

local function rebuildCards()
    for _, child in cardList:GetChildren() do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end
    local money = ClientState.get("Money") or 0
    for index, id in HQCatalog.ItemOrder do
        local item = HQCatalog.Items[id]
        if item.Category ~= category then
            continue
        end
        local owned = HQLayout.count(hq(), id)
        local max = HQLayout.maxCount(id, level())
        local cost = HQLayout.cost(id, owned)
        local locked = level() < item.UnlockLevel
        local full = owned >= max
        local card = Ui.new("TextButton", {
            Name = id,
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            AutoButtonColor = not locked and not full,
            Text = "",
            Size = UDim2.fromOffset(150, 96),
            LayoutOrder = index,
            Parent = cardList,
        })
        Ui.corner(card, 12)
        Ui.stroke(card)
        Ui.padding(card, 8, 10)
        Ui.list(card, 2)
        Ui.fit(Ui.text(card, item.Icon .. "  " .. itemName(id), 13, { Font = Enum.Font.GothamBold, TextWrapped = false, LayoutOrder = 1 }))
        local effect = if item.Effects then L("hq.effect." .. id) else L("hq.category.Decor")
        Ui.fit(Ui.text(card, effect, 11, { TextColor3 = T.SubText, TextWrapped = false, LayoutOrder = 2 }))
        Ui.text(card, owned .. " / " .. max .. "  \u{b7}  " .. item.W .. "x" .. item.D, 11, { TextColor3 = T.SubText, LayoutOrder = 3 })
        local priceText, color = Format.money(cost), if money >= cost then T.Green else T.Red
        if locked then
            priceText, color = "\u{1F512} " .. L("level.n", { level = item.UnlockLevel }), T.Muted
        elseif full then
            priceText, color = "\u{2713} " .. L("build.full"), T.Muted
        end
        Ui.text(card, priceText, 13, { Font = Enum.Font.GothamBold, TextColor3 = color, LayoutOrder = 4 })
        card.Activated:Connect(function()
            if locked or full then
                Sfx.play("Error")
                return
            end
            Sfx.play("Click")
            if item.Outdoor then
                -- garage bays have fixed slots on the parking lot outside: just take the next one
                if send("autoPlace", { item = id }).ok then
                    Sfx.play("Success")
                end
                return
            end
            local bounds = HQLayout.bounds(HQLayout.stageFor(level()))
            startGhost(id, nil, math.floor((bounds.MinX + bounds.MaxX) / 2), bounds.MaxZ - 6, 0)
        end)
    end
    local stage = HQLayout.stageFor(level())
    local nextStage = HQCatalog.Stages[stage + 1]
    infoLabel.Text = string.format(
        "%s  \u{b7}  %s%s",
        L("build.stage", { n = stage }),
        Format.money(money),
        if nextStage then "  \u{b7}  " .. L("build.grows", { level = nextStage.UnlockLevel }) else ""
    )
    for id, button in tabButtons do
        button.BackgroundColor3 = if id == category then T.BlueBg else T.Tile
        button.TextColor3 = if id == category then T.Blue else T.SubText
    end
end

local function buildGui()
    gui = Ui.new("ScreenGui", {
        Name = "BuildMode",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 9,
        Enabled = false,
        Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
    })

    local top = Ui.new("Frame", {
        Name = "Top",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 8),
        Size = UDim2.fromOffset(460, 58),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(top, 14)
    Ui.stroke(top)
    infoLabel = Ui.text(top, "", 12, { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -130, 0, 18), TextColor3 = T.SubText })
    statusLabel = Ui.text(top, "", 14, {
        Position = UDim2.fromOffset(16, 26),
        Size = UDim2.new(1, -130, 0, 24),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Ui.button(top, K("build.done"), function()
        BuildController.close()
    end, {
        Name = "Done",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(100, 38),
        BackgroundColor3 = T.GreenBg,
        TextColor3 = T.Green,
    })

    local bottom = Ui.new("Frame", {
        Name = "Bottom",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -8),
        Size = UDim2.new(1, -24, 0, 154),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(bottom, 14)
    Ui.stroke(bottom)
    Ui.new("UISizeConstraint", { MaxSize = Vector2.new(1100, 154), Parent = bottom })
    local tabs = Ui.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 30), Parent = bottom })
    Ui.list(tabs, 8, Enum.FillDirection.Horizontal)
    for index, entry in HQCatalog.Categories do
        tabButtons[entry.Id] = Ui.button(tabs, K("hq.category." .. entry.Id), function()
            category = entry.Id
            rebuildCards()
        end, { Name = entry.Id, Size = UDim2.fromOffset(110, 30), TextSize = 12, LayoutOrder = index })
    end
    cardList = Ui.new("ScrollingFrame", {
        Name = "Cards",
        Position = UDim2.fromOffset(12, 46),
        Size = UDim2.new(1, -24, 0, 102),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollingDirection = Enum.ScrollingDirection.X,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.X,
        Parent = bottom,
    })
    Ui.list(cardList, 8, Enum.FillDirection.Horizontal)

    actionBar = Ui.new("Frame", {
        Name = "Actions",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -170),
        Size = UDim2.fromOffset(0, 40),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Visible = false,
        Parent = gui,
    })
    Ui.list(actionBar, 8, Enum.FillDirection.Horizontal)
    local function action(name, text, order, background, color, onClick)
        return Ui.button(actionBar, text, onClick, {
            Name = name,
            Size = UDim2.fromOffset(118, 40),
            TextSize = 13,
            LayoutOrder = order,
            BackgroundColor3 = background,
            TextColor3 = color,
        })
    end
    placeButton = action("Place", K("build.place"), 1, T.GreenBg, T.Green, confirm)
    moveButton = action("Move", K("build.move"), 2, T.BlueBg, T.Blue, function()
        local item = selectedId and placedItem(selectedId)
        if item then
            startGhost(item.Item, item.Id, item.X, item.Z, item.R)
        end
    end)
    rotateButton = action("Rotate", Locale.format("{text} (R)", { text = K("build.rotate") }), 3, T.Tile, T.Text, rotate)
    sellButton = action("Sell", "", 4, T.RedBg, T.Red, function()
        if selectedId and send("sell", { id = selectedId }).ok then
            Sfx.play("Success")
            cancel()
        end
    end)
    cancelButton = action("Cancel", Locale.format("{text} (X)", { text = K("build.cancel") }), 5, T.Tile, T.Text, cancel)
    for _, object in gui:GetDescendants() do
        if object:IsA("GuiButton") then
            Anim.press(object, false)
        end
    end
end

-- Open / close -------------------------------------------------------------------------

local function aimCamera()
    local camera = Workspace.CurrentCamera
    local size = HQCatalog.Stages[HQLayout.stageFor(level())]
    local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
    local needed = math.max(size.Depth, size.Width / aspect) * CAMERA_MARGIN
    local height = needed / 2 / math.tan(math.rad(camera.FieldOfView / 2)) + HQCatalog.WallHeight
    local target = TRANSFORM * (ORIGIN - Vector3.new(0, 0, size.Depth / 2 + size.Depth * 0.06))
    -- screen-up points at the back wall, so the front door is at the bottom on every plot
    camera.CFrame = CFrame.lookAt(target + Vector3.new(0, height, 0), target, TRANSFORM:VectorToWorldSpace(Vector3.zAxis))
end

function BuildController.close()
    if not isOpen then
        return
    end
    isOpen = false
    clearGhost()
    clearSelection()
    for _, connection in connections do
        connection:Disconnect()
    end
    table.clear(connections)
    gui.Enabled = false
    HQRenderer.setRoofVisible(true)
    for _, other in hiddenGuis do
        other.Enabled = true
    end
    table.clear(hiddenGuis)
    local camera = Workspace.CurrentCamera
    camera.CameraType = savedCamera.Type
    camera.CFrame = savedCamera.CFrame
    if controls then
        controls:Enable()
    end
end

function BuildController.open()
    TRANSFORM = PlotLayout.myTransform()
    local player = Players.LocalPlayer
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if isOpen or not hq() or not humanoid or humanoid.Health <= 0 then
        return
    end
    isOpen = true
    local camera = Workspace.CurrentCamera
    savedCamera = { Type = camera.CameraType, CFrame = camera.CFrame }
    camera.CameraType = Enum.CameraType.Scriptable
    HQRenderer.setRoofVisible(false)
    for _, name in HIDDEN_GUIS do
        local other = player.PlayerGui:FindFirstChild(name)
        if other and other.Enabled then
            other.Enabled = false
            table.insert(hiddenGuis, other)
        end
    end
    local playerModule = player.PlayerScripts:FindFirstChild("PlayerModule")
    if playerModule then
        controls = require(playerModule):GetControls()
        controls:Disable()
    end
    gui.Enabled = true
    cancel()
    rebuildCards()

    table.insert(connections, RunService.RenderStepped:Connect(aimCamera))
    table.insert(connections, humanoid.Died:Connect(BuildController.close))
    table.insert(connections, player.CharacterRemoving:Connect(BuildController.close))
    -- Drag and drop: press on a placed item and drag it; let go to drop it there. A click
    -- without dragging selects the item (rotate / sell).
    local pressed = nil -- { Position, Item } while the mouse button is down on an item
    local dragging = false
    table.insert(connections, UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            if pressed and not dragging and (Vector2.new(input.Position.X, input.Position.Y) - pressed.Position).Magnitude > 6 then
                local item = pressed.Item
                if item and placedItem(item.Id) then
                    dragging = true
                    startGhost(item.Item, item.Id, item.X, item.Z, item.R)
                    Sfx.play("Select")
                end
            end
            moveGhost(input.Position)
        end
    end))
    table.insert(connections, UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
            return
        end
        local wasPressed = pressed
        pressed = nil
        if dragging then
            dragging = false
            if ghost and ghost.Fits then
                moveGhost(input.Position)
                confirm()
            else
                Sfx.play("Error")
                cancel()
            end
        elseif wasPressed then
            tap(wasPressed.Position)
        end
    end))
    table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
        if processed then
            return
        end
        if input.KeyCode == Enum.KeyCode.R then
            rotate()
        elseif input.KeyCode == Enum.KeyCode.X then
            cancel()
        elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
            if ghost then
                moveGhost(input.Position)
                confirm()
            else
                local position = Vector2.new(input.Position.X, input.Position.Y)
                pressed = { Position = position, Item = itemAt(position) }
            end
        elseif input.UserInputType == Enum.UserInputType.Touch then
            -- Touch: tapping moves the ghost, the Place button confirms.
            if ghost then
                moveGhost(input.Position)
            else
                tap(input.Position)
            end
        end
    end))
end

function BuildController.start()
    buildGui()
    local function refresh()
        if not isOpen then
            return
        end
        if selectedId and not placedItem(selectedId) then
            clearSelection()
        end
        rebuildCards()
        updateGhost()
        refreshActions()
    end
    for _, key in { "HQ", "Money", "Level" } do
        ClientState.observe(key, refresh)
    end
    Locale.Changed:Connect(refresh)
end

return BuildController
