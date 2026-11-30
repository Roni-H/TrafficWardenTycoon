--!nonstrict
--[[
    AdminCodesController - the redeem code tool for admins. Type /codes in the chat
    (AdminService fires AdminCodesOpen; only admins, the server checks every call again).

    Left: a form for a new code
        code (or a random one), what it gives: $ money, minutes of income, one item (pet,
        aura, nametag, trail, car ... from a picker), a 2x boost for N minutes, Legendary
        cars; how many times it can be used (1 .. unlimited) and how long it is valid.
    Right: every code with its uses, time left and status; pause / resume and delete
        (delete asks for a second click).

    Talks to CodeService through AdminCodes(action, args). Texts: admin.codes.* (English and
    Finnish; the other languages fall back to English, it is a tool for the team).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Gear = require(Shared:WaitForChild("Gear"))
local Locale = require(Shared:WaitForChild("Locale"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Window = require(Util:WaitForChild("Window"))

local L, K = Locale.get, Locale.token
local RGB = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local ACCENT = RGB(60, 220, 170)
local FIELD = RGB(14, 18, 26)

local AdminCodesController = {}

-- the picker's groups, in this order
local ITEM_SLOTS = { "Pet", "Aura", "Nametag", "Trail", "Theme", "Car", "Uniform", "Paint", "Glow", "Rims" }
local DURATIONS = { { Hours = 1, Key = "1h" }, { Hours = 24, Key = "24h" }, { Hours = 72, Key = "3d" }, { Hours = 168, Key = "7d" }, { Hours = 720, Key = "30d" }, { Hours = 0, Key = "never" } }

local function randomCode()
    local letters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" -- no 0/O, 1/I
    local out = {}
    for i = 1, 8 do
        local index = math.random(1, #letters)
        table.insert(out, string.sub(letters, index, index))
        if i == 4 then
            table.insert(out, "-")
        end
    end
    return table.concat(out)
end

local function timeLeft(seconds)
    if seconds >= 86400 then
        return string.format("%dd %dh", seconds // 86400, seconds % 86400 // 3600)
    elseif seconds >= 3600 then
        return string.format("%dh %dm", seconds // 3600, seconds % 3600 // 60)
    end
    return string.format("%dm", math.max(seconds // 60, 1))
end

local function rewardText(rewards)
    local parts = {}
    if (rewards.Money or 0) > 0 then
        table.insert(parts, Format.money(rewards.Money))
    end
    if (rewards.Cash or 0) > 0 then
        table.insert(parts, L("admin.codes.r_income", { n = rewards.Cash }))
    end
    if rewards.Item and Gear.byId[rewards.Item] then
        table.insert(parts, Gear.byId[rewards.Item].Icon .. " " .. L("gear." .. rewards.Item))
    end
    if rewards.BoostKind then
        table.insert(parts, L("admin.codes.r_boost", { kind = K("store.kind." .. rewards.BoostKind), n = rewards.BoostMinutes or 0 }))
    end
    if (rewards.Legendary or 0) > 0 then
        table.insert(parts, L("admin.codes.r_legendary", { n = rewards.Legendary }))
    end
    return table.concat(parts, "  +  ")
end

function AdminCodesController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local remote = Remotes.getFunction("AdminCodes")

    local window = Window.new({
        Name = "AdminCodes",
        Dark = true, -- an admin tool: its content keeps the dark theme (Util/Window)
        Title = K("admin.codes.title"),
        Subtitle = K("admin.codes.subtitle"),
        Icon = "\u{1F39F}\u{FE0F}",
        Accent = ACCENT,
        Size = Vector2.new(1120, 760),
        OpenKey = "AdminCodesOpen",
    })

    local function call(action, args, onDone)
        task.spawn(function()
            local ok, result = pcall(remote.InvokeServer, remote, action, args)
            if not ok or type(result) ~= "table" then
                window.toast(K("reason.connection"), "bad")
                return
            end
            if result.reason then
                window.toast(result.reason, if result.ok then "good" else "bad")
            end
            if onDone then
                onDone(result)
            end
        end)
    end

    -- small builders ----------------------------------------------------------------------
    local function caption(parent, key, order)
        local label = Ui.text(parent, K(key), 12, { Font = Enum.Font.GothamBold, TextColor3 = T.Muted, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = order, TextWrapped = false })
        return label
    end
    local function field(parent, placeholderKey, props)
        local box = Ui.new("TextBox", {
            BackgroundColor3 = FIELD,
            BorderSizePixel = 0,
            ClearTextOnFocus = false,
            Text = "",
            Font = Enum.Font.GothamBold,
            TextSize = 17,
            TextColor3 = WHITE,
            PlaceholderColor3 = T.Muted,
            TextXAlignment = Enum.TextXAlignment.Left,
            Size = UDim2.new(1, 0, 0, 40),
            Parent = parent,
        })
        for key, value in props or {} do
            box[key] = value
        end
        Ui.corner(box, 10)
        Ui.stroke(box, T.CardStroke, 1)
        Ui.padding(box, 0, 12)
        Locale.bind(box, "PlaceholderText", K(placeholderKey))
        return box
    end
    local function numberField(parent, placeholderKey, props)
        local box = field(parent, placeholderKey, props)
        box:GetPropertyChangedSignal("Text"):Connect(function()
            local digits = string.sub((string.gsub(box.Text, "%D", "")), 1, 10)
            if digits ~= box.Text then
                box.Text = digits
            end
        end)
        return box
    end
    local function row(parent, order, height)
        local frame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height or 40), LayoutOrder = order, Parent = parent })
        local list = Ui.list(frame, 8, Enum.FillDirection.Horizontal)
        list.VerticalAlignment = Enum.VerticalAlignment.Center
        return frame
    end
    -- a row of choice chips (wraps onto more lines); returns set(value) and get()
    local function chips(parent, order, options, initial, onPick)
        local frame = row(parent, order, 36)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        local layout = frame:FindFirstChildOfClass("UIListLayout")
        layout.Wraps = true
        layout.Padding = UDim.new(0, 6)
        local buttons, current = {}, initial
        local function paint()
            for value, button in buttons do
                local on = value == current
                button.BackgroundColor3 = if on then ACCENT else T.Tile
                button.TextColor3 = if on then RGB(4, 30, 24) else T.SubText
            end
        end
        for index, option in options do
            local button = Ui.new("TextButton", {
                AutoButtonColor = true,
                Size = UDim2.fromOffset(0, 32),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundColor3 = T.Tile,
                Font = Enum.Font.GothamBold,
                TextSize = 13,
                Text = "",
                LayoutOrder = index,
                Parent = frame,
            })
            Ui.corner(button, 16)
            Ui.padding(button, 0, 12)
            Locale.bind(button, "Text", option.Label)
            button.Activated:Connect(function()
                current = option.Value
                paint()
                if onPick then
                    onPick(option.Value)
                end
            end)
            buttons[option.Value] = button
        end
        paint()
        return function(value)
            current = value
            paint()
        end, function()
            return current
        end
    end

    -- layout ------------------------------------------------------------------------------
    local formScroll = Ui.scroll(window.Content, { Size = UDim2.new(0, 470, 1, 0) })
    Ui.padding(formScroll, 18, 22)
    formScroll:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 8)
    local side = Ui.new("Frame", { Position = UDim2.fromOffset(470, 0), Size = UDim2.new(1, -470, 1, 0), BackgroundColor3 = T.Surface, BorderSizePixel = 0, Parent = window.Content })

    -- form
    local order = 0
    local function nextOrder()
        order += 1
        return order
    end
    caption(formScroll, "admin.codes.code", nextOrder())
    local codeRow = row(formScroll, nextOrder())
    local codeBox = field(codeRow, "admin.codes.code_hint", { Size = UDim2.new(1, -128, 0, 40), LayoutOrder = 1 })
    codeBox:GetPropertyChangedSignal("Text"):Connect(function()
        local clean = string.sub(string.upper((string.gsub(codeBox.Text, "[^%w_%-]", ""))), 1, Config.Codes.MaxLength)
        if clean ~= codeBox.Text then
            codeBox.Text = clean
        end
    end)
    Ui.smallButton(codeRow, K("admin.codes.random"), nil, function()
        codeBox.Text = randomCode()
    end, { LayoutOrder = 2, Size = UDim2.fromOffset(120, 40) })

    Ui.sectionTitle(formScroll, K("admin.codes.rewards"), nextOrder())
    caption(formScroll, "admin.codes.money", nextOrder())
    local moneyBox = numberField(formScroll, "admin.codes.money_hint", { LayoutOrder = nextOrder() })
    caption(formScroll, "admin.codes.income", nextOrder())
    local incomeBox = numberField(formScroll, "admin.codes.income_hint", { LayoutOrder = nextOrder() })

    caption(formScroll, "admin.codes.item", nextOrder())
    local selectedItem = nil
    local itemButton = Ui.new("TextButton", {
        BackgroundColor3 = FIELD,
        AutoButtonColor = true,
        Size = UDim2.new(1, 0, 0, 44),
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        TextColor3 = WHITE,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "",
        LayoutOrder = nextOrder(),
        Parent = formScroll,
    })
    Ui.corner(itemButton, 10)
    Ui.stroke(itemButton, T.CardStroke, 1)
    Ui.padding(itemButton, 0, 12)
    local function paintItem()
        local item = selectedItem and Gear.byId[selectedItem]
        itemButton.Text = if item then item.Icon .. "  " .. L("gear." .. item.Id) .. "   \u{1F53D}" else L("admin.codes.no_item") .. "   \u{1F53D}"
        itemButton.TextColor3 = if item then WHITE else T.Muted
    end

    caption(formScroll, "admin.codes.boost", nextOrder())
    local boostOptions = { { Value = "", Label = K("admin.codes.none") } }
    for _, kind in Monetization.BoostKinds do
        table.insert(boostOptions, { Value = kind, Label = K("store.kind." .. kind) })
    end
    local _, getBoost = chips(formScroll, nextOrder(), boostOptions, "")
    local boostMinutes = numberField(formScroll, "admin.codes.boost_minutes", { LayoutOrder = nextOrder(), Text = "30" })

    caption(formScroll, "admin.codes.legendary", nextOrder())
    local legendaryBox = numberField(formScroll, "admin.codes.legendary_hint", { LayoutOrder = nextOrder() })

    Ui.sectionTitle(formScroll, K("admin.codes.limits"), nextOrder())
    caption(formScroll, "admin.codes.uses", nextOrder())
    local usesRow = row(formScroll, nextOrder())
    local usesBox = numberField(usesRow, "admin.codes.uses_hint", { Size = UDim2.new(1, -160, 0, 40), LayoutOrder = 1, Text = "100" })
    local unlimited = false
    local unlimitedButton = Ui.smallButton(usesRow, K("admin.codes.unlimited"), nil, nil, { LayoutOrder = 2, Size = UDim2.fromOffset(150, 40) })
    local function paintUnlimited()
        unlimitedButton.BackgroundColor3 = if unlimited then ACCENT else T.Tile
        unlimitedButton.TextColor3 = if unlimited then RGB(4, 30, 24) else T.SubText
        usesBox.TextEditable = not unlimited
        usesBox.TextTransparency = if unlimited then 0.6 else 0
    end
    unlimitedButton.Activated:Connect(function()
        unlimited = not unlimited
        paintUnlimited()
    end)

    caption(formScroll, "admin.codes.valid", nextOrder())
    local hoursBox
    local durationOptions = {}
    for _, duration in DURATIONS do
        table.insert(durationOptions, { Value = duration.Hours, Label = K("admin.codes.d_" .. duration.Key) })
    end
    local setDuration, getDuration = chips(formScroll, nextOrder(), durationOptions, 168, function(hours)
        hoursBox.Text = if hours > 0 then tostring(hours) else ""
    end)
    hoursBox = numberField(formScroll, "admin.codes.hours_hint", { LayoutOrder = nextOrder(), Text = "168" })
    hoursBox.FocusLost:Connect(function()
        setDuration(tonumber(hoursBox.Text) or 0)
    end)

    local createButton = Ui.button(formScroll, K("admin.codes.create"), nil, { LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 52), TextSize = 18 })
    createButton.BackgroundColor3 = ACCENT
    createButton.TextColor3 = RGB(4, 30, 24)
    Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 12), LayoutOrder = nextOrder(), Parent = formScroll })

    -- list of codes
    local header = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), Parent = side })
    Ui.padding(header, 12, 18)
    local countLabel = Ui.text(header, "", 18, { Font = Enum.Font.GothamBlack, Size = UDim2.new(1, -140, 1, 0), TextWrapped = false })
    local refreshButton = Ui.smallButton(header, K("admin.codes.refresh"), nil, nil, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(130, 36) })
    local listScroll = Ui.scroll(side, { Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56) })
    Ui.padding(listScroll, 6, 18)
    listScroll:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 10)

    local codes, serverNow, receivedAt = {}, os.time(), os.clock()
    local confirmDelete = nil

    local function drawList()
        for _, child in listScroll:GetChildren() do
            if child:IsA("GuiObject") then
                child:Destroy()
            end
        end
        countLabel.Text = L("admin.codes.count", { n = #codes })
        if #codes == 0 then
            Ui.text(listScroll, K("admin.codes.empty"), 14, { TextColor3 = T.SubText, Size = UDim2.new(1, 0, 0, 40) })
            return
        end
        local now = serverNow + (os.clock() - receivedAt)
        for index, code in codes do
            local expired = (code.ExpiresAt or 0) > 0 and now >= code.ExpiresAt
            local usedUp = (code.MaxUses or 0) > 0 and (code.Uses or 0) >= code.MaxUses
            local statusKey, statusColor = "admin.codes.s_active", T.Green
            if code.Disabled then
                statusKey, statusColor = "admin.codes.s_paused", T.Amber
            elseif expired then
                statusKey, statusColor = "admin.codes.s_expired", T.Red
            elseif usedUp then
                statusKey, statusColor = "admin.codes.s_used_up", T.Red
            end
            local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 112), LayoutOrder = index, Parent = listScroll })
            Ui.corner(card, 14)
            Ui.stroke(card, statusColor:Lerp(T.Card, 0.5), 1.5)
            -- a read-only box, so the code can be selected and copied (Ctrl+C)
            local codeText = Ui.new("TextBox", {
                Position = UDim2.fromOffset(16, 12),
                Size = UDim2.new(1, -300, 0, 30),
                BackgroundTransparency = 1,
                Text = code.Code,
                TextEditable = false,
                ClearTextOnFocus = false,
                Font = Enum.Font.GothamBlack,
                TextSize = 22,
                TextColor3 = WHITE,
                TextXAlignment = Enum.TextXAlignment.Left,
                Parent = card,
            })
            codeText.Selectable = true
            local status = Ui.text(card, L(statusKey), 12, {
                Position = UDim2.new(1, -280, 0, 16),
                Size = UDim2.fromOffset(0, 22),
                AutomaticSize = Enum.AutomaticSize.X,
                BackgroundTransparency = 0,
                BackgroundColor3 = statusColor:Lerp(Color3.new(0, 0, 0), 0.6),
                TextColor3 = statusColor,
                Font = Enum.Font.GothamBlack,
                TextWrapped = false,
            })
            Ui.corner(status, 11)
            Ui.padding(status, 0, 10)
            Ui.text(card, rewardText(code.Rewards or {}), 14, { Position = UDim2.fromOffset(16, 46), Size = UDim2.new(1, -170, 0, 20), TextColor3 = T.Green, Font = Enum.Font.GothamBold, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
            local uses = L("admin.codes.uses_of", { n = code.Uses or 0, max = if (code.MaxUses or 0) > 0 then tostring(code.MaxUses) else "\u{221E}" })
            local valid = if (code.ExpiresAt or 0) == 0 then L("admin.codes.never_expires")
                elseif expired then L("admin.codes.expired_ago")
                else L("admin.codes.expires_in", { time = timeLeft(code.ExpiresAt - now) })
            Ui.text(card, uses .. "   \u{b7}   " .. valid .. "   \u{b7}   " .. L("admin.codes.by", { name = code.CreatedBy or "?" }), 12, {
                Position = UDim2.fromOffset(16, 74),
                Size = UDim2.new(1, -170, 0, 26),
                TextColor3 = T.SubText,
                TextWrapped = false,
                TextTruncate = Enum.TextTruncate.AtEnd,
            })
            local pause = Ui.smallButton(card, K(if code.Disabled then "admin.codes.resume" else "admin.codes.pause"), nil, function()
                call("toggle", { Code = code.Code }, function(result)
                    if result.ok and result.codes then
                        codes, serverNow, receivedAt = result.codes, result.Now or os.time(), os.clock()
                        drawList()
                    end
                end)
            end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -140, 1, -12), Size = UDim2.fromOffset(120, 34) })
            pause.LayoutOrder = 1
            local delete = Ui.smallButton(card, K(if confirmDelete == code.Code then "admin.codes.delete_sure" else "admin.codes.delete"), "bad", function()
                if confirmDelete ~= code.Code then
                    confirmDelete = code.Code
                    drawList()
                    return
                end
                confirmDelete = nil
                call("delete", { Code = code.Code }, function(result)
                    if result.ok and result.codes then
                        codes, serverNow, receivedAt = result.codes, result.Now or os.time(), os.clock()
                        drawList()
                    end
                end)
            end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(120, 34) })
            delete.LayoutOrder = 2
        end
    end

    local function refresh()
        call("list", nil, function(result)
            if result.ok and result.codes then
                codes, serverNow, receivedAt = result.codes, result.Now or os.time(), os.clock()
                confirmDelete = nil
                drawList()
            end
        end)
    end
    refreshButton.Activated:Connect(refresh)

    -- item picker: an overlay over the window with every item by slot
    local picker = Ui.new("Frame", { BackgroundColor3 = T.Background, BackgroundTransparency = 0.02, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 20, Parent = window.Content })
    local pickerScroll = Ui.scroll(picker, { Size = UDim2.fromScale(1, 1) })
    Ui.padding(pickerScroll, 18, 22)
    local function pick(id)
        selectedItem = id
        paintItem()
        picker.Visible = false
    end
    local pickerOrder = 0
    local function pickerOrderNext()
        pickerOrder += 1
        return pickerOrder
    end
    local noneButton = Ui.smallButton(pickerScroll, K("admin.codes.no_item"), nil, function()
        pick(nil)
    end, { LayoutOrder = pickerOrderNext(), Size = UDim2.fromOffset(200, 40) })
    noneButton.ZIndex = 21
    local groups = {}
    for _, item in Gear.byId do
        if not item.None and not item.Stock and not item.Starter then
            groups[item.Slot] = groups[item.Slot] or {}
            table.insert(groups[item.Slot], item)
        end
    end
    for _, slot in ITEM_SLOTS do
        local list = groups[slot]
        if list then
            table.sort(list, function(a, b)
                return (if a.Exclusive or a.Pass then 1 else 0) > (if b.Exclusive or b.Pass then 1 else 0)
                    or ((a.Exclusive or a.Pass) == (b.Exclusive or b.Pass) and (a.Level or 1) < (b.Level or 1))
            end)
            Ui.text(pickerScroll, K("admin.codes.slot." .. slot), 15, { Font = Enum.Font.GothamBlack, TextColor3 = ACCENT, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = pickerOrderNext() }).ZIndex = 21
            local grid = Ui.grid(pickerScroll, 5, 64, 8, { LayoutOrder = pickerOrderNext() })
            for index, item in list do
                local tile = Ui.new("TextButton", {
                    BackgroundColor3 = T.Tile,
                    AutoButtonColor = true,
                    Text = "",
                    Font = Enum.Font.GothamBold,
                    TextSize = 13,
                    TextColor3 = WHITE,
                    TextWrapped = true,
                    LayoutOrder = index,
                    ZIndex = 21,
                    Parent = grid,
                })
                Ui.corner(tile, 10)
                if item.Exclusive or item.Pass then
                    Ui.stroke(tile, RGB(255, 205, 60), 1.5)
                end
                Locale.bind(tile, "Text", Locale.format("{icon} {name}", { icon = item.Icon, name = K("gear." .. item.Id) }))
                tile.Activated:Connect(function()
                    pick(item.Id)
                end)
            end
        end
    end
    itemButton.Activated:Connect(function()
        picker.Visible = true
    end)
    paintItem()
    paintUnlimited()

    -- create
    createButton.Activated:Connect(function()
        Anim.pop(createButton)
        local spec = {
            Code = codeBox.Text,
            Money = tonumber(moneyBox.Text) or 0,
            Cash = tonumber(incomeBox.Text) or 0,
            Item = selectedItem,
            BoostKind = if getBoost() ~= "" then getBoost() else nil,
            BoostMinutes = tonumber(boostMinutes.Text) or 0,
            Legendary = tonumber(legendaryBox.Text) or 0,
            MaxUses = if unlimited then 0 else math.max(tonumber(usesBox.Text) or 1, 1),
            Hours = tonumber(hoursBox.Text) or 0,
        }
        call("create", spec, function(result)
            if result.ok and result.codes then
                codes, serverNow, receivedAt = result.codes, result.Now or os.time(), os.clock()
                drawList()
                codeBox.Text = ""
            end
        end)
    end)

    window.Opened:Connect(function()
        picker.Visible = false
        refresh()
    end)
    Remotes.get("AdminCodesOpen").OnClientEvent:Connect(function()
        if player:GetAttribute("IsAdmin") then
            window.open()
        end
    end)
    Locale.Changed:Connect(function()
        paintItem()
        drawList()
    end)
end

return AdminCodesController
