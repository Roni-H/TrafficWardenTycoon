--!nonstrict
--[[
    BuildController - the office build mode, opened from the computer (Office) or the tablet.

    The camera looks down into one storey at a time (or the front yard). At the bottom:
    a preview card of the item and a grid of item tiles with 3D thumbnails, in tabs (Work,
    Machines, Furniture, Decor, Yard, Style). On the right: the floor picker (Yard, 1, 2, 3).
    Pick a tile, move the ghost and click (or Place on touch) to buy and place it; it stays
    in hand so several can go in a row. Drag a placed item to move it, click it to rotate or
    sell it. Changing the floor while moving an item carries it to that floor.

    Keys: R rotate, X cancel, Delete sell, Q / E floor down / up, wheel or pinch zoom,
    WASD / arrows move the view. HQLayout decides what is allowed and the server
    (HQService) checks the same rules again.

    The computer desk (the Studio model Plot_<i>.CompanyOffice) is picked, dragged and
    turned on the ground floor like an item (id COMPUTER_ID, HQCatalog.ComputerItem), but
    never sold; HQService "moveComputer" saves it and PlotService moves the model.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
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
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))

local Client = script.Parent.Parent
local HQFolder = Client:WaitForChild("HQ")
local HQModels = require(HQFolder:WaitForChild("HQModels"))
local HQRenderer = require(HQFolder:WaitForChild("HQRenderer"))
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local CharacterLock = require(Util:WaitForChild("CharacterLock"))

local L, K = Locale.get, Locale.token
local T = Ui.Theme
local CELL = HQCatalog.CellSize
-- Build mode works in the canonical office space (HQCatalog.Origin, front towards -Z);
-- TRANSFORM carries it onto this player's plot (PlotLayout.myTransform, set in open).
local ORIGIN = HQCatalog.Origin
local TRANSFORM = CFrame.identity
local CAMERA_MARGIN = 1.3 -- room around the floor for the panels
-- Every other ScreenGui is hidden in build mode, except these (messages the player needs).
local KEEP_GUIS = { Notifications = true }
local GOOD, BAD = Color3.fromRGB(80, 220, 120), Color3.fromRGB(240, 80, 70)
local PANEL_HEIGHT = 236
local TILE = Vector2.new(96, 84)
local PAN_SPEED = 46 -- studs per second at zoom 1
local STYLE_TAB = "Style"
local COMPUTER_ID = "Computer" -- the computer desk where an item id would be

local BuildController = {}

local isOpen = false
local gui, scales = nil, {}
local statusLabel, infoLabel, actionBar, placeButton, moveButton, rotateButton, sellButton, cancelButton
local floorLabel, floorSub, floorUp, floorDown
local preview = {} -- { Viewport, Name, Desc, Effect, Price, ItemId }
local tabButtons = {}
local gridHolder, styleHolder
local tileSets = {} -- [category] = { Frame, Entries = { [itemId] = entry } }
local category = HQCatalog.Categories[1].Id
local viewFloor = 1 -- 0 = the yard
local ghost = nil -- { ItemId, MoveId?, X, Z, R, F, Model, Plate, Fits }
local selectedId = nil
local highlight = nil
local connections = {}
local savedCamera = nil
local hiddenGuis = {}
local busy = false
local zoom, pan = 1, Vector2.zero
local promptsWereEnabled = true

local function hq()
    return ClientState.get("HQ")
end

-- The office's level (the party owner's for a co-owner): it decides size and storeys.
local function level()
    local view = ClientState.get("HQView")
    return (view and view.Level) or ClientState.get("Level") or 1
end

local function floorCount()
    return HQLayout.floorsFor(level())
end

local function accent()
    local state = hq()
    local options = HQCatalog.Styles.Accent
    return (options[state and state.Style and state.Style.Accent or 1] or options[1]).Color
end

-- The computer desk as an item ({ Id, Item, X, Z, R, F }).
local function computerItem()
    local x, z, r = HQLayout.computerSpot(hq())
    return { Id = COMPUTER_ID, Item = HQCatalog.ComputerItem, X = x, Z = z, R = r, F = 1 }
end

local function computerModel()
    local plot = PlotLayout.myPlot()
    local park = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("HQPark")
    local lot = plot and park and park:FindFirstChild("Plot_" .. plot)
    return lot and lot:FindFirstChild("CompanyOffice")
end

-- A look-alike of the computer desk for the ghost and the preview: no prompt, no seat, no
-- tags (a tagged copy would become a second working computer on this client).
local function computerCopy()
    local original = computerModel()
    if not original then
        return nil
    end
    local copy = original:Clone()
    for _, object in { copy, table.unpack(copy:GetDescendants()) } do
        for _, tag in object:GetTags() do
            object:RemoveTag(tag)
        end
        if object:IsA("ProximityPrompt") or object:IsA("BaseScript") or object:IsA("LayerCollector") then
            object:Destroy()
        elseif object:IsA("Seat") then
            object.Disabled = true
        end
        if object:IsA("BasePart") then
            object.Anchored = true
            object.CanTouch = false
        end
    end
    return copy
end

-- The world model of a placed item (or of the computer desk).
local function modelOf(id)
    return if id == COMPUTER_ID then computerModel() else HQRenderer.getModel(id)
end

local function placedItem(id)
    if id == COMPUTER_ID then
        return computerItem()
    end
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

-- 3D thumbnails ---------------------------------------------------------------------------

local function fillViewport(viewport, itemId)
    viewport:ClearAllChildren()
    if not itemId or not HQCatalog.Items[itemId] then
        return
    end
    local model = if itemId == HQCatalog.ComputerItem then computerCopy() else HQModels.build(itemId, { Accent = accent(), Name = "HQ" })
    if not model then
        return
    end
    model.Parent = viewport
    local camera = Instance.new("Camera")
    camera.FieldOfView = 38
    local centre, size = model:GetBoundingBox()
    local radius = math.max(size.Magnitude / 2, 1)
    local direction = Vector3.new(0.85, 0.75, -1.3).Unit -- from the front, a little above
    camera.CFrame = CFrame.lookAt(centre.Position + direction * radius / math.sin(math.rad(19)) * 1.05, centre.Position)
    camera.Parent = viewport
    viewport.CurrentCamera = camera
end

local function newViewport(parent, props)
    local viewport = Ui.new("ViewportFrame", {
        BackgroundTransparency = 1,
        Ambient = Color3.fromRGB(170, 172, 180),
        LightColor = Color3.fromRGB(255, 250, 240),
        LightDirection = Vector3.new(-0.6, -1, 0.8),
    })
    for key, value in props or {} do
        viewport[key] = value
    end
    viewport.Parent = parent
    return viewport
end

-- Floors ----------------------------------------------------------------------------------

local function floorTitle(floor)
    return if floor == 0 then L("build.yard") else L("build.floor", { n = floor })
end

local function refreshFloorPanel()
    if not floorLabel then
        return
    end
    floorLabel.Text = if viewFloor == 0 then "\u{1F333}" else tostring(viewFloor)
    floorSub.Text = floorTitle(viewFloor)
    local top = floorCount()
    local nextFloor = HQCatalog.Floors[top + 1]
    floorUp.Text = if viewFloor < top then "\u{25B2}" elseif nextFloor then "\u{1F512}" else "\u{25B2}"
    floorUp.TextTransparency = if viewFloor < top or nextFloor then 0 else 0.6
    floorDown.TextTransparency = if viewFloor > 0 then 0 else 0.6
end

-- Which floor an item goes on when it is picked while looking at `floor`.
local function floorForItem(itemId, floor)
    local item = HQCatalog.Items[itemId]
    if item.Yard then
        return 0
    end
    if floor == 0 then
        return 1
    end
    return floor
end

local updateGhost, clearSelection, refreshActions, refreshPreview

local function setFloor(floor, quiet)
    local top = floorCount()
    if floor > top then
        local nextFloor = HQCatalog.Floors[top + 1]
        if nextFloor and not quiet then
            status(K("build.floor_locked", { n = top + 1, level = nextFloor.UnlockLevel }), BAD)
            Sfx.play("Error")
        end
        return
    end
    floor = math.clamp(floor, 0, top)
    if floor == viewFloor then
        return
    end
    viewFloor = floor
    pan = Vector2.zero
    HQRenderer.setViewFloor(if floor == 0 then nil else floor)
    clearSelection()
    if ghost then
        -- carry the item along when the floor fits it (moving between storeys)
        local definition = HQCatalog.Items[ghost.ItemId]
        local fits = if definition.Yard then floor == 0 else floor >= 1
        if fits then
            ghost.F = floor
            updateGhost()
        end
    end
    if not quiet then
        Sfx.play("Swipe")
        status(floorTitle(floor))
    end
    refreshFloorPanel()
    refreshActions()
end

-- Selection and ghost ------------------------------------------------------------------

refreshActions = function()
    local item = selectedId and placedItem(selectedId)
    placeButton.Visible = ghost ~= nil
    rotateButton.Visible = (ghost ~= nil and not HQCatalog.Items[ghost.ItemId].Outdoor) or (item ~= nil and not HQCatalog.Items[item.Item].Outdoor)
    cancelButton.Visible = ghost ~= nil or item ~= nil
    moveButton.Visible = ghost == nil and item ~= nil and not HQCatalog.Items[item.Item].Outdoor
    sellButton.Visible = ghost == nil and item ~= nil and not HQCatalog.Items[item.Item].Fixed
    actionBar.Visible = cancelButton.Visible
    if item and not ghost then
        local definition = HQCatalog.Items[item.Item]
        if not definition.Fixed then
            sellButton.Text = L("common.sell_for", { amount = Format.money(HQLayout.sellPrice(item.Item, HQLayout.count(hq(), item.Item))) })
        end
        status(itemName(item.Item) .. (if definition.Effects then "  \u{b7}  " .. L("hq.effect." .. item.Item) else ""))
    end
end

clearSelection = function()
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
        local model = ghost.MoveId and modelOf(ghost.MoveId)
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

updateGhost = function()
    if not ghost then
        return
    end
    local cframe = TRANSFORM * HQLayout.worldCFrame(ghost.ItemId, ghost.X, ghost.Z, ghost.R, ghost.F)
    local w, d = HQLayout.footprint(ghost.ItemId, ghost.R)
    local fits, reason = HQLayout.canPlace(hq(), level(), ghost.ItemId, ghost.X, ghost.Z, ghost.R, ghost.MoveId, ghost.F)
    ghost.Fits = fits
    ghost.Model:PivotTo((cframe + Vector3.new(0, 0.15, 0)) * ghost.PivotOffset)
    ghost.Plate.Size = Vector3.new(w * CELL, 0.1, d * CELL)
    ghost.Plate.CFrame = CFrame.new(cframe.Position + Vector3.new(0, 0.25, 0)) * TRANSFORM.Rotation
    ghost.Plate.Color = if fits then GOOD else BAD
    if fits then
        local name = itemName(ghost.ItemId)
        status(if ghost.MoveId or HQCatalog.Items[ghost.ItemId].Fixed
            then name
            else name .. "  \u{b7}  " .. Format.money(HQLayout.cost(ghost.ItemId, HQLayout.count(hq(), ghost.ItemId))))
    else
        status(reason, BAD)
    end
end

local function startGhost(itemId, moveId, x, z, r, floor)
    clearGhost()
    clearSelection()
    local isComputer = itemId == HQCatalog.ComputerItem
    local model = (if isComputer then computerCopy() else HQModels.build(itemId, { Accent = accent() })) or Instance.new("Model")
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
    -- the Studio desk's pivot is not its footprint's centre (PlotService measured the offset)
    local desk = isComputer and computerModel()
    local offset = desk and desk:GetAttribute("PivotOffset")
    local pivotOffset = if typeof(offset) == "CFrame" then offset else CFrame.identity
    ghost = { ItemId = itemId, MoveId = moveId, X = x, Z = z, R = r, F = floor, Model = model, Plate = plate, PivotOffset = pivotOffset }
    local original = moveId and modelOf(moveId)
    if original then
        for _, part in original:GetDescendants() do
            if part:IsA("BasePart") then
                part.LocalTransparencyModifier = 0.8
            end
        end
    end
    preview.ItemId = itemId
    refreshPreview()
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
        Sfx.play("Click")
    elseif selectedId == COMPUTER_ID then
        local item = computerItem()
        local r = (item.R + 1) % 4
        if not HQLayout.canPlace(hq(), level(), item.Item, item.X, item.Z, r, nil, 1) then
            -- 8 x 7 cells may not turn on the spot: carry it so it can slide to a free place
            startGhost(item.Item, COMPUTER_ID, item.X, item.Z, r, 1)
            return
        end
        if send("moveComputer", { x = item.X, z = item.Z, r = r }).ok then
            Sfx.play("Click")
        end
    elseif selectedId then
        local item = placedItem(selectedId)
        if item and not HQCatalog.Items[item.Item].Outdoor
            and send("move", { id = item.Id, x = item.X, z = item.Z, r = (item.R + 1) % 4, f = HQLayout.floorOf(item) }).ok then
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
    if current.MoveId == COMPUTER_ID then
        if send("moveComputer", { x = current.X, z = current.Z, r = current.R }).ok then
            Sfx.play("Select")
            cancel()
        end
    elseif current.MoveId then
        if send("move", { id = current.MoveId, x = current.X, z = current.Z, r = current.R, f = current.F }).ok then
            Sfx.play("Select")
            cancel()
        end
    elseif send("place", { item = current.ItemId, x = current.X, z = current.Z, r = current.R, f = current.F }).ok then
        Sfx.play("Success")
        -- Keep the ghost so several can be placed in a row (the new state redraws the tiles),
        -- unless that was the last one allowed.
        task.delay(0.2, function()
            if ghost ~= current then
                return
            end
            if HQLayout.count(hq(), current.ItemId) >= HQLayout.maxCount(current.ItemId, level()) then
                cancel()
            else
                updateGhost()
            end
        end)
    end
end

local function select(id)
    clearGhost()
    clearSelection()
    local model = modelOf(id)
    if not model then
        return
    end
    selectedId = id
    highlight = Instance.new("Highlight")
    highlight.FillColor = Color3.fromRGB(90, 170, 255)
    highlight.FillTransparency = 0.6
    highlight.Adornee = model
    highlight.Parent = gui
    local item = placedItem(id)
    preview.ItemId = item and item.Item
    refreshPreview()
    Sfx.play("Select")
    refreshActions()
end

local function sellSelected()
    if selectedId == COMPUTER_ID then
        Sfx.play("Error")
        status(K("build.computer_fixed"), BAD)
        return
    end
    if selectedId and send("sell", { id = selectedId }).ok then
        Sfx.play("Success")
        cancel()
    end
end

-- Pointer ------------------------------------------------------------------------------

local function pointerCell(position)
    local camera = Workspace.CurrentCamera
    local ray = camera:ScreenPointToRay(position.X, position.Y)
    if math.abs(ray.Direction.Y) < 0.01 then
        return nil
    end
    local planeY = ORIGIN.Y + HQCatalog.floorY(viewFloor)
    local point = ray.Origin + ray.Direction * ((planeY - ray.Origin.Y) / ray.Direction.Y)
    point = TRANSFORM:PointToObjectSpace(point) -- back into the canonical office space
    return (point.X - ORIGIN.X) / CELL, (ORIGIN.Z - point.Z) / CELL
end

-- The free spot closest to (x, z) within a few cells, so the ghost slides into place
-- instead of turning red when the pointer is a little off.
local SNAP_CELLS = 3
local function nearestFit(itemId, x, z, r, moveId, floor)
    local state, lvl = hq(), level()
    if HQLayout.canPlace(state, lvl, itemId, x, z, r, moveId, floor) then
        return x, z
    end
    for radius = 1, SNAP_CELLS do
        local best, bestDistance = nil, math.huge
        for dx = -radius, radius do
            for dz = -radius, radius do
                if math.max(math.abs(dx), math.abs(dz)) == radius then
                    local distance = dx * dx + dz * dz
                    if distance < bestDistance and HQLayout.canPlace(state, lvl, itemId, x + dx, z + dz, r, moveId, floor) then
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

-- Items you can click while looking at this floor (garage bays from the ground and yard).
local function clickable(item)
    local definition = HQCatalog.Items[item.Item]
    if not definition then
        return false
    end
    if definition.Outdoor then
        return viewFloor <= 1
    end
    return HQLayout.floorOf(item) == viewFloor
end

-- The placed item under a screen point, or nil. Flat items (rugs) only when nothing
-- stands on top of them.
local function itemAt(position)
    local cx, cz = pointerCell(position)
    if not cx then
        return nil
    end
    local flatHit = nil
    for _, item in hq().Items do
        if clickable(item) then
            local w, d = HQLayout.footprint(item.Item, item.R)
            if cx >= item.X and cx < item.X + w and cz >= item.Z and cz < item.Z + d then
                if HQCatalog.Items[item.Item].Flat then
                    flatHit = flatHit or item
                else
                    return item
                end
            end
        end
    end
    if viewFloor == 1 then
        local x, z, w, d = HQLayout.computerRect(hq())
        if cx >= x and cx < x + w and cz >= z and cz < z + d then
            return computerItem()
        end
    end
    return flatHit
end

local function moveGhost(position)
    local cx, cz = pointerCell(position)
    if ghost and cx then
        local w, d = HQLayout.footprint(ghost.ItemId, ghost.R)
        local x, z = nearestFit(ghost.ItemId, math.round(cx - w / 2), math.round(cz - d / 2), ghost.R, ghost.MoveId, ghost.F)
        if x ~= ghost.X or z ~= ghost.Z then
            ghost.X, ghost.Z = x, z
            updateGhost()
        end
    end
end

local function tap(position)
    local item = itemAt(position)
    if item then
        select(item.Id)
        return
    end
    cancel()
end

-- Picking a tile ------------------------------------------------------------------------

local function pickItem(id)
    local item = HQCatalog.Items[id]
    local owned = HQLayout.count(hq(), id)
    preview.ItemId = id
    refreshPreview()
    if level() < item.UnlockLevel then
        status(K("level.unlocks_at", { level = item.UnlockLevel }), BAD)
        Sfx.play("Error")
        return
    end
    if owned >= HQLayout.maxCount(id, level()) then
        status(K("build.full"), BAD)
        Sfx.play("Error")
        return
    end
    Sfx.play("Click")
    if item.Outdoor then
        -- garage bays have fixed slots on the parking lot outside: just take the next one
        if send("autoPlace", { item = id }).ok then
            Sfx.play("Success")
            status(K("build.garage_placed"), GOOD)
        end
        return
    end
    local floor = floorForItem(id, viewFloor)
    if floor ~= viewFloor then
        setFloor(floor, true)
        refreshFloorPanel()
    end
    local bounds = HQLayout.floorBounds(level(), floor)
    local w, d = HQLayout.footprint(id, 0)
    local x, z = nearestFit(id, math.floor((bounds.MinX + bounds.MaxX - w) / 2), math.floor((bounds.MinZ + bounds.MaxZ - d) / 2), 0, nil, floor)
    startGhost(id, nil, x, z, 0, floor)
end

-- Panels -------------------------------------------------------------------------------

refreshPreview = function()
    local id = preview.ItemId
    local item = id and HQCatalog.Items[id]
    if preview.Shown ~= id then
        preview.Shown = id
        fillViewport(preview.Viewport, id)
    end
    if not item then
        preview.Name.Text = L("build.preview_empty")
        preview.Desc.Text = L("build.preview_hint")
        preview.Effect.Text = ""
        preview.Price.Text = ""
        return
    end
    preview.Name.Text = item.Icon .. "  " .. itemName(id)
    preview.Desc.Text = L("hq.desc." .. id)
    preview.Effect.Text = if item.Effects then "\u{2B06} " .. L("hq.effect." .. id) else ""
    local owned, max = HQLayout.count(hq(), id), HQLayout.maxCount(id, level())
    local cost = HQLayout.cost(id, owned)
    local where = if item.Yard then L("build.yard") elseif item.Outdoor then L("hq.garage_sign") else L("build.inside")
    if item.Fixed then
        preview.Price.Text = string.format("%dx%d  \u{b7}  %s", item.W, item.D, L("build.floor", { n = 1 }))
        return
    end
    preview.Price.Text = string.format("%s  \u{b7}  %d / %d  \u{b7}  %dx%d  \u{b7}  %s", if cost == 0 then L("build.free") else Format.money(cost), owned, max, item.W, item.D, where)
end

local function makeTile(parent, id, order)
    local item = HQCatalog.Items[id]
    local tile = Ui.new("TextButton", {
        Name = id,
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = order,
        Parent = parent,
    })
    Ui.corner(tile, 10)
    local stroke = Ui.stroke(tile, T.CardStroke, 1.5)
    local viewport = newViewport(tile, { Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -8, 0, 50) })
    fillViewport(viewport, id)
    local name = Ui.text(tile, itemName(id), 11, {
        Position = UDim2.fromOffset(4, 51),
        Size = UDim2.new(1, -8, 0, 14),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local price = Ui.text(tile, "", 11, {
        Position = UDim2.fromOffset(4, 66),
        Size = UDim2.new(1, -8, 0, 14),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local count = Ui.text(tile, "", 10, {
        Position = UDim2.fromOffset(5, 3),
        Size = UDim2.fromOffset(40, 12),
        TextColor3 = T.SubText,
        TextWrapped = false,
        ZIndex = 3,
    })
    local badge = Ui.text(tile, if item.Effects then "\u{2B06}" else "", 11, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -4, 0, 2),
        Size = UDim2.fromOffset(16, 14),
        TextColor3 = T.Green,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
        ZIndex = 3,
    })
    _ = badge
    local lock = Ui.new("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(8, 10, 14),
        BackgroundTransparency = 0.35,
        Font = Enum.Font.GothamBlack,
        TextSize = 12,
        TextColor3 = T.SubText,
        Text = "",
        Visible = false,
        ZIndex = 4,
        Parent = tile,
    })
    Ui.corner(lock, 10)
    tile.MouseEnter:Connect(function()
        tile.BackgroundColor3 = T.TileHover
        stroke.Color = T.Accent
        if not ghost and not selectedId then
            preview.ItemId = id
            refreshPreview()
        end
    end)
    tile.MouseLeave:Connect(function()
        tile.BackgroundColor3 = T.Tile
        stroke.Color = T.CardStroke
    end)
    tile.Activated:Connect(function()
        pickItem(id)
    end)
    Anim.press(tile, false)
    return { Tile = tile, Name = name, Price = price, Count = count, Lock = lock }
end

local function tileSet(categoryId)
    local set = tileSets[categoryId]
    if set then
        return set
    end
    local frame = Ui.new("ScrollingFrame", {
        Name = categoryId,
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        ScrollBarImageColor3 = T.Muted,
        ScrollingDirection = Enum.ScrollingDirection.X,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.X,
        Visible = false,
        Parent = gridHolder,
    })
    Ui.new("UIGridLayout", {
        CellSize = UDim2.fromOffset(TILE.X, TILE.Y),
        CellPadding = UDim2.fromOffset(6, 6),
        FillDirection = Enum.FillDirection.Vertical,
        FillDirectionMaxCells = 2,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = frame,
    })
    set = { Frame = frame, Entries = {} }
    for index, id in HQCatalog.ItemOrder do
        if HQCatalog.Items[id].Category == categoryId then
            set.Entries[id] = makeTile(frame, id, index)
        end
    end
    tileSets[categoryId] = set
    return set
end

local function refreshTiles()
    local set = tileSets[category]
    if not set then
        return
    end
    local money = ClientState.get("Money") or 0
    for id, entry in set.Entries do
        local item = HQCatalog.Items[id]
        local owned = HQLayout.count(hq(), id)
        local max = HQLayout.maxCount(id, level())
        local cost = HQLayout.cost(id, owned)
        local locked = level() < item.UnlockLevel
        entry.Count.Text = owned .. "/" .. max
        entry.Lock.Visible = locked
        if locked then
            entry.Lock.Text = "\u{1F512}\n" .. L("level.n", { level = item.UnlockLevel })
        end
        if owned >= max then
            entry.Price.Text = "\u{2713} " .. L("build.full")
            entry.Price.TextColor3 = T.Muted
        elseif cost == 0 then
            entry.Price.Text = L("build.free")
            entry.Price.TextColor3 = T.Green
        else
            entry.Price.Text = Format.money(cost)
            entry.Price.TextColor3 = if money >= cost then T.Green else T.Red
        end
    end
end

-- Style tab: rows of swatches (walls, floor, roof, facade, yard, brand colour, floor plan).
local function rebuildStyles()
    for _, child in styleHolder:GetChildren() do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end
    local state = hq()
    local lvl = level()
    local rows = {}
    for _, key in HQCatalog.StyleOrder do
        table.insert(rows, { Title = K("hq.style." .. key), Options = HQCatalog.Styles[key], Current = state.Style[key] or 1, Key = key })
    end
    table.insert(rows, { Title = K("build.layout"), Options = HQCatalog.Layouts, Current = state.Layout or 1, Layout = true })
    for order, row in rows do
        local line = Ui.new("Frame", { Size = UDim2.new(1, -8, 0, 60), BackgroundTransparency = 1, LayoutOrder = order, Parent = styleHolder })
        Ui.text(line, row.Title, 12, { Size = UDim2.fromOffset(96, 60), Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
        local swatches = Ui.new("Frame", { Position = UDim2.fromOffset(100, 0), Size = UDim2.new(1, -100, 1, 0), BackgroundTransparency = 1, Parent = line })
        Ui.list(swatches, 6, Enum.FillDirection.Horizontal)
        for index, option in row.Options do
            local locked = lvl < option.UnlockLevel
            local current = index == row.Current
            local color = option.Color or option.GlassColor or T.Tile
            local swatch = Ui.new("TextButton", {
                Size = UDim2.fromOffset(70, 56),
                BackgroundColor3 = T.Tile,
                AutoButtonColor = not locked,
                Text = "",
                LayoutOrder = index,
                Parent = swatches,
            })
            Ui.corner(swatch, 8)
            Ui.stroke(swatch, if current then T.Accent else T.CardStroke, if current then 2.5 else 1)
            local chip = Ui.new("Frame", { Position = UDim2.fromOffset(6, 5), Size = UDim2.new(1, -12, 0, 26), BackgroundColor3 = color, Parent = swatch })
            Ui.corner(chip, 6)
            if row.Layout then
                chip.BackgroundColor3 = T.Card
                Ui.text(chip, "\u{1F3E2}", 16, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
            end
            local name = if row.Layout then L("hq.layout." .. option.Id) else L("hq.look." .. option.Id)
            Ui.fit(Ui.text(swatch, if locked then "\u{1F512} " .. L("level.n", { level = option.UnlockLevel }) else name, 10, {
                Position = UDim2.fromOffset(3, 34),
                Size = UDim2.new(1, -6, 0, 16),
                TextColor3 = if locked then T.Muted else T.Text,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextWrapped = false,
            }))
            swatch.Activated:Connect(function()
                if locked then
                    status(K("level.unlocks_at", { level = option.UnlockLevel }), BAD)
                    Sfx.play("Error")
                    return
                end
                Sfx.play("Click")
                local result = if row.Layout
                    then send("setLayout", { layout = index })
                    else send("setStyle", { key = row.Key, value = index })
                if result.ok then
                    status(name, GOOD)
                end
            end)
        end
    end
end

local function showCategory(categoryId)
    category = categoryId
    for id, button in tabButtons do
        local active = id == categoryId
        button.BackgroundColor3 = if active then T.Accent else T.Tile
        button.TextColor3 = if active then T.OnAccent else T.SubText
    end
    local styles = categoryId == STYLE_TAB
    styleHolder.Visible = styles
    gridHolder.Visible = not styles
    if styles then
        rebuildStyles()
        return
    end
    for id, set in tileSets do
        set.Frame.Visible = id == categoryId
    end
    tileSet(categoryId).Frame.Visible = true
    refreshTiles()
    -- yard things are placed on the yard: look there
    if categoryId == "Yard" and viewFloor ~= 0 and not ghost then
        setFloor(0, true)
    elseif categoryId ~= "Yard" and viewFloor == 0 and not ghost then
        setFloor(1, true)
    end
end

local function refreshInfo()
    local stage = HQLayout.stageFor(level())
    local nextStage = HQCatalog.Stages[stage + 1]
    infoLabel.Text = string.format(
        "%s  \u{b7}  %s  \u{b7}  %s%s",
        L("build.stage", { n = stage }),
        L("build.floors", { n = floorCount(), max = #HQCatalog.Floors }),
        Format.money(ClientState.get("Money") or 0),
        if nextStage then "  \u{b7}  " .. L("build.grows", { level = nextStage.UnlockLevel }) else ""
    )
end

local function scaled(frame)
    local scale = Ui.new("UIScale", { Parent = frame })
    table.insert(scales, scale)
    return scale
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

    -- Top: what is going on + Done
    local top = Ui.new("Frame", {
        Name = "Top",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 8),
        Size = UDim2.fromOffset(560, 62),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        Parent = gui,
    })
    scaled(top)
    Ui.corner(top, 14)
    Ui.stroke(top)
    infoLabel = Ui.text(top, "", 12, { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -140, 0, 16), TextColor3 = T.SubText, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    statusLabel = Ui.text(top, "", 14, {
        Position = UDim2.fromOffset(16, 22),
        Size = UDim2.new(1, -140, 0, 20),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Ui.text(top, K("build.keys"), 10, { Position = UDim2.fromOffset(16, 43), Size = UDim2.new(1, -140, 0, 14), TextColor3 = T.Muted, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    Ui.button(top, K("build.done"), function()
        BuildController.close()
    end, {
        Name = "Done",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(110, 42),
        BackgroundColor3 = T.Accent,
        TextColor3 = T.OnAccent,
    })

    -- Right: the floor picker
    local floors = Ui.new("Frame", {
        Name = "Floors",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.4, 0),
        Size = UDim2.fromOffset(92, 196),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        Parent = gui,
    })
    scaled(floors)
    Ui.corner(floors, 14)
    Ui.stroke(floors)
    floorUp = Ui.button(floors, "\u{25B2}", function()
        setFloor(viewFloor + 1)
    end, { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(72, 44), TextSize = 20 })
    floorLabel = Ui.text(floors, "1", 40, {
        Position = UDim2.fromOffset(0, 60),
        Size = UDim2.new(1, 0, 0, 44),
        Font = Enum.Font.GothamBlack,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    floorSub = Ui.text(floors, "", 12, {
        Position = UDim2.fromOffset(4, 104),
        Size = UDim2.new(1, -8, 0, 22),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(floorSub)
    floorDown = Ui.button(floors, "\u{25BC}", function()
        setFloor(viewFloor - 1)
    end, { Position = UDim2.fromOffset(10, 140), Size = UDim2.fromOffset(72, 44), TextSize = 20 })

    -- Bottom: preview card + tabs + item grid
    local bottom = Ui.new("Frame", {
        Name = "Bottom",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -8),
        Size = UDim2.new(1, -24, 0, PANEL_HEIGHT),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        Parent = gui,
    })
    scaled(bottom)
    Ui.corner(bottom, 16)
    Ui.stroke(bottom)
    Ui.new("UISizeConstraint", { MaxSize = Vector2.new(1240, PANEL_HEIGHT), Parent = bottom })

    local card = Ui.new("Frame", {
        Name = "Preview",
        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.new(0, 220, 1, -20),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = bottom,
    })
    Ui.corner(card, 12)
    Ui.stroke(card)
    preview.Viewport = newViewport(card, { Position = UDim2.fromOffset(6, 4), Size = UDim2.new(1, -12, 0, 92) })
    preview.Name = Ui.text(card, "", 14, { Position = UDim2.fromOffset(10, 98), Size = UDim2.new(1, -20, 0, 18), Font = Enum.Font.GothamBlack, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    preview.Desc = Ui.text(card, "", 11, { Position = UDim2.fromOffset(10, 118), Size = UDim2.new(1, -20, 0, 44), TextColor3 = T.SubText, TextYAlignment = Enum.TextYAlignment.Top })
    preview.Effect = Ui.text(card, "", 11, { Position = UDim2.fromOffset(10, 164), Size = UDim2.new(1, -20, 0, 14), Font = Enum.Font.GothamBold, TextColor3 = T.Green, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    preview.Price = Ui.text(card, "", 11, { Position = UDim2.fromOffset(10, 182), Size = UDim2.new(1, -20, 0, 26), Font = Enum.Font.GothamBold, TextColor3 = T.Accent, TextYAlignment = Enum.TextYAlignment.Top })

    local right = Ui.new("Frame", { Position = UDim2.fromOffset(240, 10), Size = UDim2.new(1, -250, 1, -20), BackgroundTransparency = 1, Parent = bottom })
    -- X in the top-right corner of the panel: leave build mode (same as Done)
    local closeButton = Ui.button(right, "\u{2715}", function()
        BuildController.close()
    end, {
        Name = "Close",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(40, 32),
        TextSize = 16,
        BackgroundColor3 = T.RedBg,
        TextColor3 = T.Red,
    })
    closeButton.ZIndex = 3
    local tabs = Ui.new("ScrollingFrame", {
        Size = UDim2.new(1, -48, 0, 34),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        ScrollingDirection = Enum.ScrollingDirection.X,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.X,
        Parent = right,
    })
    Ui.list(tabs, 6, Enum.FillDirection.Horizontal)
    local tabList = {}
    for _, entry in HQCatalog.Categories do
        table.insert(tabList, { Id = entry.Id, Icon = entry.Icon, Text = K("hq.category." .. entry.Id) })
    end
    table.insert(tabList, { Id = STYLE_TAB, Icon = "\u{1F3A8}", Text = K("build.style_tab") })
    for index, entry in tabList do
        tabButtons[entry.Id] = Ui.button(tabs, Locale.format("{icon} {text}", { icon = entry.Icon, text = entry.Text }), function()
            Sfx.play("Click")
            showCategory(entry.Id)
        end, { Name = entry.Id, Size = UDim2.fromOffset(128, 32), TextSize = 12, LayoutOrder = index })
    end
    gridHolder = Ui.new("Frame", { Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 1, -42), BackgroundTransparency = 1, Parent = right })
    styleHolder = Ui.new("ScrollingFrame", {
        Position = UDim2.fromOffset(0, 42),
        Size = UDim2.new(1, 0, 1, -42),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        ScrollBarImageColor3 = T.Muted,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.XY,
        Visible = false,
        Parent = right,
    })
    Ui.list(styleHolder, 4)

    -- Actions for the item in hand / the selected item
    actionBar = Ui.new("Frame", {
        Name = "Actions",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -(PANEL_HEIGHT + 18)),
        Size = UDim2.fromOffset(0, 42),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Visible = false,
        Parent = gui,
    })
    scaled(actionBar)
    Ui.list(actionBar, 8, Enum.FillDirection.Horizontal)
    local function action(name, text, order, background, color, onClick)
        return Ui.button(actionBar, text, onClick, {
            Name = name,
            Size = UDim2.fromOffset(124, 42),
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
            startGhost(item.Item, item.Id, item.X, item.Z, item.R, HQLayout.floorOf(item))
        end
    end)
    rotateButton = action("Rotate", Locale.format("{text} (R)", { text = K("build.rotate") }), 3, T.Tile, T.Text, rotate)
    sellButton = action("Sell", "", 4, T.RedBg, T.Red, sellSelected)
    cancelButton = action("Cancel", Locale.format("{text} (X)", { text = K("build.cancel") }), 5, T.Tile, T.Text, cancel)
    for _, object in gui:GetDescendants() do
        if object:IsA("GuiButton") then
            Anim.press(object, false)
        end
    end
end

-- Camera -------------------------------------------------------------------------------

local function fitScales()
    local camera = Workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local scale = math.clamp(math.min(viewport.Y / 820, viewport.X / 1100), 0.55, 1)
    for _, object in scales do
        object.Scale = scale
    end
end

local function aimCamera(dt)
    local camera = Workspace.CurrentCamera
    -- WASD / arrows move the view (screen up = towards the back wall)
    if not UserInputService:GetFocusedTextBox() then
        local move = Vector2.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
            move += Vector2.new(0, 1)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
            move -= Vector2.new(0, 1)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
            move -= Vector2.new(1, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
            move += Vector2.new(1, 0)
        end
        if move.Magnitude > 0 then
            pan += move.Unit * PAN_SPEED * zoom * (dt or 0)
            pan = Vector2.new(math.clamp(pan.X, -60, 60), math.clamp(pan.Y, -60, 60))
        end
    end
    local width, depth, centreZ
    if viewFloor == 0 then
        local yard = HQCatalog.Yard
        width = (yard.MaxX - yard.MinX + 1) * CELL
        depth = (yard.MaxZ - yard.MinZ + 1) * CELL + 8
        centreZ = (yard.MinZ + yard.MaxZ + 1) / 2 * CELL - 4
    else
        local size = HQCatalog.Stages[HQLayout.stageFor(level())]
        width, depth = size.Width, size.Depth
        centreZ = size.Depth / 2 + size.Depth * 0.08
    end
    local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
    local needed = math.max(depth, width / aspect) * CAMERA_MARGIN * zoom
    local height = needed / 2 / math.tan(math.rad(camera.FieldOfView / 2)) + 4
    local floorHeight = HQCatalog.floorY(viewFloor)
    local target = TRANSFORM * (ORIGIN + Vector3.new(pan.X, floorHeight, -centreZ + pan.Y))
    -- screen-up points at the back wall, so the front door is at the bottom on every plot
    camera.CFrame = CFrame.lookAt(target + Vector3.new(0, height, 0), target, TRANSFORM:VectorToWorldSpace(Vector3.zAxis))
end

-- Open / close -------------------------------------------------------------------------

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
    HQRenderer.setViewFloor(nil)
    ProximityPromptService.Enabled = promptsWereEnabled
    for _, other in hiddenGuis do
        other.Enabled = true
    end
    table.clear(hiddenGuis)
    local camera = Workspace.CurrentCamera
    camera.CameraType = savedCamera.Type
    camera.CFrame = savedCamera.CFrame
    CharacterLock.unlock("Build")
end

-- The storey the character stands on (so build mode opens where the player is).
local function standingFloor()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        return 1
    end
    local local_ = TRANSFORM:PointToObjectSpace(root.Position)
    local height = local_.Y - ORIGIN.Y
    local best = 1
    for floor = 1, floorCount() do
        if height >= HQCatalog.floorY(floor) - 1 then
            best = floor
        end
    end
    if best == 1 and (ORIGIN.Z - local_.Z) > HQCatalog.Stages[HQLayout.stageFor(level())].Depth + 4 then
        return 0 -- out in front: the yard
    end
    return best
end

function BuildController.open(startFloor)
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
    zoom, pan = 1, Vector2.zero
    viewFloor = -1 -- so setFloor below always applies
    setFloor(math.clamp(startFloor or standingFloor(), 0, floorCount()), true)
    promptsWereEnabled = ProximityPromptService.Enabled
    ProximityPromptService.Enabled = false
    -- the whole HUD (money, tasks, side buttons, phone, minimap) steps aside for the panels
    for _, other in player.PlayerGui:GetChildren() do
        if other:IsA("ScreenGui") and other ~= gui and other.Enabled and not KEEP_GUIS[other.Name] then
            other.Enabled = false
            table.insert(hiddenGuis, other)
        end
    end
    -- the office pads (desk / hire / garage) float above every floor: hide them meanwhile
    local pads = Workspace:FindFirstChild("OfficePads")
    if pads then
        for _, object in pads:GetDescendants() do
            if (object:IsA("BillboardGui") or object:IsA("ProximityPrompt")) and object.Enabled then
                object.Enabled = false
                table.insert(hiddenGuis, object)
            end
        end
    end
    -- WASD moves the view here, not the character
    CharacterLock.lock("Build")
    gui.Enabled = true
    fitScales()
    cancel()
    preview.ItemId = nil
    refreshPreview()
    refreshInfo()
    refreshFloorPanel()
    showCategory(if viewFloor == 0 then "Yard" else (if category == "Yard" or category == STYLE_TAB then HQCatalog.Categories[1].Id else category))

    table.insert(connections, RunService.RenderStepped:Connect(aimCamera))
    table.insert(connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScales))
    table.insert(connections, humanoid.Died:Connect(BuildController.close))
    table.insert(connections, player.CharacterRemoving:Connect(BuildController.close))
    -- Drag and drop: press on a placed item and drag it; let go to drop it there. A click
    -- without dragging selects the item (rotate / sell).
    local pressed = nil -- { Position, Item } while the mouse button is down on an item
    local dragging = false
    table.insert(connections, UserInputService.InputChanged:Connect(function(input, processed)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            if pressed and not dragging and (Vector2.new(input.Position.X, input.Position.Y) - pressed.Position).Magnitude > 6 then
                local item = pressed.Item
                if item and placedItem(item.Id) and not HQCatalog.Items[item.Item].Outdoor then
                    dragging = true
                    startGhost(item.Item, item.Id, item.X, item.Z, item.R, HQLayout.floorOf(item))
                    Sfx.play("Select")
                end
            end
            moveGhost(input.Position)
        elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
            zoom = math.clamp(zoom * (1 - input.Position.Z * 0.1), 0.4, 1.6)
        end
    end))
    local pinchStart = nil
    table.insert(connections, UserInputService.TouchPinch:Connect(function(_, scale, _, state, processed)
        if processed then
            return
        end
        if state == Enum.UserInputState.Begin then
            pinchStart = zoom
        elseif pinchStart then
            zoom = math.clamp(pinchStart / math.max(scale, 0.1), 0.4, 1.6)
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
        local key = input.KeyCode
        if key == Enum.KeyCode.R then
            rotate()
        elseif key == Enum.KeyCode.X or key == Enum.KeyCode.Escape then
            cancel()
        elseif key == Enum.KeyCode.Delete or key == Enum.KeyCode.Backspace then
            sellSelected()
        elseif key == Enum.KeyCode.E or key == Enum.KeyCode.PageUp then
            setFloor(viewFloor + 1)
        elseif key == Enum.KeyCode.Q or key == Enum.KeyCode.PageDown then
            setFloor(viewFloor - 1)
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

function BuildController.isOpen()
    return isOpen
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
        refreshInfo()
        refreshFloorPanel()
        if category == STYLE_TAB then
            rebuildStyles()
        else
            refreshTiles()
        end
        refreshPreview()
        updateGhost()
        refreshActions()
    end
    for _, key in { "HQ", "Money", "Level", "HQView" } do
        ClientState.observe(key, refresh)
    end
    Locale.Changed:Connect(function()
        -- tile names are plain texts: build the tiles again in the new language
        for _, set in tileSets do
            set.Frame:Destroy()
        end
        table.clear(tileSets)
        if isOpen then
            showCategory(category)
        end
        refresh()
    end)
end

return BuildController
