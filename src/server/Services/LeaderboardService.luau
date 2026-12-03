--!nonstrict
--[[
    LeaderboardService - richest players, shown with their rank (rebirths) and level.

      * Global top 10 by money from an OrderedDataStore (every player's money is written
        every 2 minutes and when they leave); refreshed every 60 s. In Studio without API
        access, or before the first read, the players on this server are used.
      * In the HQ Park: a big Top 10 board and a gold podium with the #1 player's avatar.
      * StateService key "Leaderboard" = { Top = { { UserId, Name, Money, Level, Rebirths } }, Source }.

    An OrderedDataStore keeps one number per player, so the rank (rebirths) and level ride
    along in it: score = money * 1000 + rebirths * 100 + level (see encode). It still sorts by
    money first; money is capped at MONEY_CAP so the score stays an exact integer.

    The same write also puts the plain money into MONEY_STORE_NAME (key = UserId): the
    Creator Hub > Leaderboard (Roblox's own in-game board) reads that store and shows the
    stored number as it is, so it can't use the packed score above.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Format)
local Locale = require(Shared.Locale)
local Rebirth = require(Shared.Rebirth)

local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local LeaderboardService = {}

-- Studio gets its own store (like DataService), so test money never reaches the real board.
-- v2: the score also carries rank and level (v1 held money only, so it is not read any more).
local STORE_NAME = "RichestPlayers_v2" .. (if RunService:IsStudio() then "_Studio" else "")
-- plain money for the Creator Hub leaderboard (data store "RichestMoney_v1", key template {UserId})
local MONEY_STORE_NAME = "RichestMoney_v1" .. (if RunService:IsStudio() then "_Studio" else "")
local WRITE_SECONDS = 120
local READ_SECONDS = 60
local MONEY_CAP = 9e12 -- 9e12 * 1000 + 999 < 2^53: the score is still an exact integer

local store = nil
local moneyStore = nil
local top = {} -- { { UserId, Name, Money, Level, Rebirths } }
local source = "Server"
local names = {}
local lastWrite = {}

local function nameOf(userId)
    if names[userId] then
        return names[userId]
    end
    local player = Players:GetPlayerByUserId(userId)
    if player then
        names[userId] = player.DisplayName
        return names[userId]
    end
    local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
    names[userId] = if ok then name else ("#" .. userId)
    return names[userId]
end

local function moneyOf(data): number
    return math.clamp(math.floor(data.Money or 0), 0, MONEY_CAP)
end

local function encode(data): number
    local rebirths = math.clamp(math.floor(data.Rebirths or 0), 0, 9)
    local level = math.clamp(math.floor(data.Level or 1), 0, 99)
    return moneyOf(data) * 1000 + rebirths * 100 + level
end

local function decode(score)
    score = math.max(math.floor(tonumber(score) or 0), 0)
    return score // 1000, (score % 1000) // 100, score % 100 -- money, rebirths, level
end

local function entryFor(player, data)
    return {
        UserId = player.UserId,
        Name = player.DisplayName,
        Money = moneyOf(data),
        Level = data.Level or 1,
        Rebirths = data.Rebirths or 0,
    }
end

local function serverTop()
    local list = {}
    for _, player in Players:GetPlayers() do
        local data = DataService.get(player)
        if data then
            table.insert(list, entryFor(player, data))
        end
    end
    table.sort(list, function(a, b)
        return a.Money > b.Money
    end)
    while #list > 10 do
        table.remove(list)
    end
    return list
end

-- In Studio with API access off every call fails and the engine logs it, so the first such
-- error switches the store off for the rest of the session (the server list is used).
local function checkError(err)
    local message = tostring(err)
    if string.find(message, "StudioAccessToApisNotAllowed", 1, true)
        or string.find(message, "API access is not enabled", 1, true)
        or string.find(message, "Studio access to APIs is not allowed", 1, true) then
        if store then
            warn("[LeaderboardService] DataStore API access is off in Studio: showing this server's players only")
        end
        store = nil
        moneyStore = nil
    end
end

local function writeMoney(player)
    local data = DataService.get(player)
    if not store or not data then
        return
    end
    lastWrite[player] = os.clock()
    local ok, err = pcall(function()
        store:SetAsync(tostring(player.UserId), encode(data))
    end)
    if not ok then
        checkError(err)
        return
    end
    if moneyStore then
        local moneyOk, moneyErr = pcall(function()
            moneyStore:SetAsync(tostring(player.UserId), moneyOf(data))
        end)
        if not moneyOk then
            checkError(moneyErr)
        end
    end
end

local function readTop()
    if not store then
        return false
    end
    local ok, pages = pcall(function()
        return store:GetSortedAsync(false, 10)
    end)
    if not ok then
        checkError(pages)
        return false
    end
    if not pages then
        return false
    end
    local list = {}
    for _, entry in pages:GetCurrentPage() do
        local userId = tonumber(entry.key)
        if userId then
            local money, rebirths, level = decode(entry.value)
            table.insert(list, { UserId = userId, Name = nameOf(userId), Money = money, Level = level, Rebirths = rebirths })
        end
    end
    -- players online are shown as they are right now (a promotion resets money and level)
    for index, item in list do
        local player = Players:GetPlayerByUserId(item.UserId)
        local data = player and DataService.get(player)
        if data then
            list[index] = entryFor(player, data)
        end
    end
    table.sort(list, function(a, b)
        return a.Money > b.Money
    end)
    top = list
    source = "Global"
    return true
end

function LeaderboardService.state()
    return { Top = top, Source = source }
end

-- World boards -------------------------------------------------------------------------------

local board, boardRows, podium, statue, statueUserId, podiumLabel

local GOLD = Color3.fromRGB(255, 200, 50)

local function part(parent, name, size, cframe, color, material)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.CFrame = cframe
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Anchored = true
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Parent = parent
    return p
end

local function buildWorld()
    local map = Workspace:FindFirstChild("Map")
    local park = map and map:FindFirstChild("HQPark")
    if not park then
        return
    end
    local old = park:FindFirstChild("HallOfFame")
    if old then
        old:Destroy()
    end
    local folder = Instance.new("Model")
    folder.Name = "HallOfFame"
    -- on the grass north of the park (beside the parking lot), facing the street the second
    -- row's offices face
    local base = CFrame.new(1460, 284, -2062)
    local facing = CFrame.Angles(0, math.pi, 0) -- front towards +Z (the park)
    part(folder, "Plaza", Vector3.new(150, 3.6, 60), base * CFrame.new(0, -1.4, 5), Color3.fromRGB(70, 72, 82), Enum.Material.Cobblestone)

    -- Top 10 board
    local boardCF = base * CFrame.new(-38, 14, -6) * facing
    board = part(folder, "Board", Vector3.new(44, 26, 1.2), boardCF, Color3.fromRGB(20, 22, 32))
    part(folder, "BoardFrame", Vector3.new(46, 28, 0.8), boardCF * CFrame.new(0, 0, 0.6), GOLD, Enum.Material.Metal)
    for _, side in { -1, 1 } do
        part(folder, "Leg", Vector3.new(1.2, 14, 1.2), base * CFrame.new(-38 + side * 18, 0.5 + 7 - 7, -6) * CFrame.new(0, 3.5, 0), Color3.fromRGB(50, 52, 60), Enum.Material.Metal)
    end
    local gui = Instance.new("SurfaceGui")
    gui.Name = "Top10"
    gui.Face = Enum.NormalId.Front
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 24
    gui.LightInfluence = 0
    gui.Brightness = 1.4
    gui.Parent = board
    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.fromScale(0.04, 0.02)
    title.Size = UDim2.fromScale(0.92, 0.12)
    title.Font = Enum.Font.GothamBlack
    title.TextScaled = true
    title.TextColor3 = GOLD
    title:SetAttribute("LocaleKey", "board.top_title")
    title.Text = Locale.get("board.top_title")
    CollectionService:AddTag(title, Locale.TEXT_TAG)
    title.Parent = gui
    boardRows = {}
    for index = 1, 10 do
        local row = Instance.new("TextLabel")
        row.BackgroundTransparency = if index % 2 == 0 then 1 else 0.9
        row.BackgroundColor3 = Color3.new(1, 1, 1)
        row.Position = UDim2.fromScale(0.04, 0.16 + (index - 1) * 0.082)
        row.Size = UDim2.fromScale(0.92, 0.075)
        row.Font = Enum.Font.GothamBold
        row.TextScaled = true
        row.TextXAlignment = Enum.TextXAlignment.Left
        row.TextColor3 = if index == 1 then GOLD elseif index <= 3 then Color3.fromRGB(220, 225, 235) else Color3.fromRGB(180, 186, 200)
        row.Text = ""
        row.Parent = gui
        boardRows[index] = row
    end

    -- Podium for the richest player
    local podiumCF = base * CFrame.new(26, 0, -4)
    podium = part(folder, "Podium", Vector3.new(16, 5, 16), podiumCF * CFrame.new(0, 2.5, 0), GOLD, Enum.Material.Metal)
    podium.Reflectance = 0.15
    part(folder, "PodiumBase", Vector3.new(20, 1.5, 20), podiumCF * CFrame.new(0, 0.75, 0), Color3.fromRGB(40, 42, 50), Enum.Material.Marble)
    local plaque = part(folder, "Plaque", Vector3.new(14, 4, 0.4), podiumCF * CFrame.new(0, 2.6, 8.15), Color3.fromRGB(24, 26, 34))
    local pg = Instance.new("SurfaceGui")
    pg.Face = Enum.NormalId.Back
    pg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    pg.PixelsPerStud = 30
    pg.LightInfluence = 0
    pg.Parent = plaque
    podiumLabel = Instance.new("TextLabel")
    podiumLabel.BackgroundTransparency = 1
    podiumLabel.Size = UDim2.fromScale(1, 1)
    podiumLabel.Font = Enum.Font.GothamBlack
    podiumLabel.TextScaled = true
    podiumLabel.TextColor3 = GOLD
    podiumLabel.Text = ""
    podiumLabel.Parent = pg
    -- "RICHEST PLAYER" over the statue: only when the player walks up to the podium (about
    -- 1-2 m from its edge), not across the whole park (NearBillboard, ProximityController)
    local sign = Instance.new("BillboardGui")
    sign.Name = "RichestSign"
    sign.Size = UDim2.fromOffset(300, 60)
    sign.StudsOffsetWorldSpace = Vector3.new(0, 22, 0)
    sign.MaxDistance = 120
    sign.LightInfluence = 0
    sign.Enabled = false
    sign.Adornee = podium
    sign:SetAttribute("NearDistance", 6) -- studs from the podium's side (1 stud = 0.28 m)
    CollectionService:AddTag(sign, "NearBillboard")
    sign.Parent = podium
    local signText = Instance.new("TextLabel")
    signText.BackgroundTransparency = 1
    signText.Size = UDim2.fromScale(1, 1)
    signText.Font = Enum.Font.GothamBlack
    signText.TextScaled = true
    signText.TextColor3 = GOLD
    signText.TextStrokeTransparency = 0.2
    signText:SetAttribute("LocaleKey", "board.richest")
    signText.Text = Locale.get("board.richest")
    CollectionService:AddTag(signText, Locale.TEXT_TAG)
    signText.Parent = sign
    local light = Instance.new("SpotLight")
    light.Face = Enum.NormalId.Top
    light.Color = Color3.fromRGB(255, 230, 160)
    light.Brightness = 3
    light.Range = 30
    light.Angle = 60
    light.Parent = podium
    folder.Parent = park
end

local function placeStatue(entry)
    if not podium then
        return
    end
    if not entry then
        if statue then
            statue:Destroy()
            statue = nil
        end
        statueUserId = nil
        podiumLabel.Text = ""
        return
    end
    podiumLabel.Text = string.format("%s %s  \u{b7}  %s", Rebirth.rank(entry.Rebirths).Icon, entry.Name, Format.money(entry.Money))
    if statueUserId == entry.UserId and statue then
        return
    end
    statueUserId = entry.UserId
    task.spawn(function()
        local ok, model = pcall(Players.CreateHumanoidModelFromUserId, Players, entry.UserId)
        if not ok or not model or statueUserId ~= entry.UserId then
            return
        end
        if statue then
            statue:Destroy()
        end
        model.Name = "RichestStatue"
        for _, d in model:GetDescendants() do
            if d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide = false
            elseif d:IsA("Script") or d:IsA("LocalScript") then
                d:Destroy()
            end
        end
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        if humanoid then
            humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        end
        model:ScaleTo(2.6)
        local top = podium.Position.Y + podium.Size.Y / 2
        model:PivotTo(CFrame.new(podium.Position.X, top + 20, podium.Position.Z) * CFrame.Angles(0, math.pi, 0))
        -- stand the feet on the podium (accessories don't count: they can be huge)
        local lowest, head = math.huge, model:FindFirstChild("Head")
        for _, d in model:GetDescendants() do
            if d:IsA("BasePart") and not d:FindFirstAncestorWhichIsA("Accessory") and d.Name ~= "HumanoidRootPart" then
                lowest = math.min(lowest, d.Position.Y - d.Size.Y / 2)
            end
        end
        if lowest < math.huge then
            model:PivotTo(model:GetPivot() + Vector3.new(0, top - lowest + 0.05, 0))
        end
        local crown = Instance.new("Part")
        crown.Name = "Crown"
        crown.Shape = Enum.PartType.Cylinder
        crown.Size = Vector3.new(1.1, 2.8, 2.8)
        crown.Color = GOLD
        crown.Material = Enum.Material.Metal
        crown.Reflectance = 0.3
        crown.Anchored = true
        crown.CanCollide = false
        local headTop = if head then head.Position.Y + head.Size.Y / 2 else top + 14
        crown.CFrame = CFrame.new(podium.Position.X, headTop + 2.2, podium.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
        crown.Parent = model
        model.Parent = podium.Parent
        statue = model
    end)
end

local function refreshWorld()
    if not boardRows then
        return
    end
    for index, row in boardRows do
        local entry = top[index]
        local medal = if index == 1 then "\u{1F947}" elseif index == 2 then "\u{1F948}" elseif index == 3 then "\u{1F949}" else tostring(index) .. "."
        -- world text is the same for everyone, so only symbols and numbers: rank icon, "Lv"
        row.Text = if entry
            then string.format(
                "  %s  %s %s   Lv %d   %s",
                medal,
                Rebirth.rank(entry.Rebirths).Icon,
                entry.Name,
                entry.Level or 1,
                Format.money(entry.Money)
            )
            else ""
        row.BackgroundTransparency = if entry and index % 2 == 1 then 0.9 else 1
    end
    placeStatue(top[1])
end

local function refresh()
    if not readTop() then
        top = serverTop()
        source = "Server"
    end
    refreshWorld()
    for _, player in Players:GetPlayers() do
        GameEvents.fire("LeaderboardChanged", player)
    end
end

function LeaderboardService.start()
    local ok, result = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, STORE_NAME)
    store = if ok then result else nil
    local moneyOk, moneyResult = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, MONEY_STORE_NAME)
    moneyStore = if moneyOk then moneyResult else nil
    buildWorld()
    Players.PlayerRemoving:Connect(function(player)
        writeMoney(player)
        lastWrite[player] = nil
        task.delay(1, refresh)
    end)
    task.spawn(function()
        task.wait(8)
        while true do
            for _, player in Players:GetPlayers() do
                if not lastWrite[player] or os.clock() - lastWrite[player] > WRITE_SECONDS then
                    writeMoney(player)
                end
            end
            refresh()
            task.wait(READ_SECONDS)
        end
    end)
    -- the server list follows money quickly while there is no global data
    local function followServer()
        if source == "Server" then
            top = serverTop()
        end
    end
    GameEvents.on("MoneyChanged", followServer)
    GameEvents.on("ProgressChanged", followServer)
    GameEvents.on("Rebirth", followServer)
    task.spawn(function()
        while true do
            task.wait(10)
            if source == "Server" then
                refreshWorld()
                for _, player in Players:GetPlayers() do
                    GameEvents.fire("LeaderboardChanged", player)
                end
            end
        end
    end)
end

return LeaderboardService
