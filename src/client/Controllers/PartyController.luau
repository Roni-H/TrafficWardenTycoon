--!nonstrict
--[[
    PartyController - the company team window and the invite popup.

      * Team window (UiBus "ToggleParty", top bar 👥): your team, roles, and the players on
        this server you can invite as Worker or Co-owner - plus online friends who play this
        game on another server (Player:GetFriendsOnlineAsync; the server checks friendship
        again and sends the invite cross-server, see PartyCrossServer).
      * Invite popup: when someone invites you (remote PartyInvite) a card drops in at the
        top with Accept / Decline and a countdown. CrossServer invites say that accepting
        takes you to the inviter's server.
    State comes from ClientState "Party" (PartyService.state on the server).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

local L, K = Locale.get, Locale.token

local GOLD = Color3.fromRGB(255, 205, 60)
local ROLE_COLOR = { Owner = GOLD, CoOwner = Color3.fromRGB(190, 140, 255), Worker = Color3.fromRGB(90, 200, 255) }

local CROSS = Config.Party.CrossServer

local PartyController = {}

-- Online friends in this game but on another server: { { UserId, Name } }, re-read at most
-- every CROSS.FriendsRefreshSeconds (Roblox caches the call for 30 s anyway).
local friends = {}
local friendsReadAt = -math.huge
local friendsLoading = false

local function refreshFriends(onDone)
    if friendsLoading or os.clock() - friendsReadAt < CROSS.FriendsRefreshSeconds then
        return
    end
    friendsLoading = true
    task.spawn(function()
        local player = Players.LocalPlayer
        local ok, result = pcall(player.GetFriendsOnlineAsync, player, 200)
        friendsLoading = false
        friendsReadAt = os.clock()
        if not ok or type(result) ~= "table" then
            return
        end
        local list = {}
        for _, friend in result do
            if
                type(friend) == "table"
                and type(friend.VisitorId) == "number"
                and friend.PlaceId == game.PlaceId
                and type(friend.GameId) == "string"
                and friend.GameId ~= game.JobId
            then
                table.insert(list, { UserId = friend.VisitorId, Name = friend.DisplayName or friend.UserName or "?" })
                if #list >= CROSS.MaxFriendsShown then
                    break
                end
            end
        end
        friends = list
        onDone()
    end)
end

local function send(action, args)
    local remote = Remotes.getFunction("PartyAction")
    local ok, result = pcall(remote.InvokeServer, remote, action, args or {})
    if not ok or type(result) ~= "table" then
        UiBus.call("Toast", K("reason.connection"), "bad")
        Sfx.play("Error")
        return nil
    end
    if result.reason then
        UiBus.call("Toast", result.reason, if result.ok then "good" else "bad")
    end
    Sfx.play(if result.ok then "Success" else "Error")
    return result
end

local function avatar(parent, userId, size)
    local image = Ui.new("ImageLabel", {
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = Ui.Theme.Tile,
        Image = "",
        Parent = parent,
    })
    Ui.corner(image, size / 2)
    task.spawn(function()
        local ok, content = pcall(Players.GetUserThumbnailAsync, Players, userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        if ok and image.Parent then
            image.Image = content
        end
    end)
    return image
end

function PartyController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "Party",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        -- the dim reaches every edge, under a phone's notch too (the card is centred)
        ScreenInsets = Enum.ScreenInsets.None,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 12,
        Parent = player:WaitForChild("PlayerGui"),
    })

    -- Team window ----------------------------------------------------------------------------
    local dim = Ui.new("TextButton", {
        Name = "Dim",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.45,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        Parent = gui,
    })
    local window = Ui.new("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(720, 560),
        BackgroundColor3 = T.Surface,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(window, 24)
    Ui.stroke(window, ROLE_COLOR.CoOwner, 2)
    local scale = Ui.new("UIScale", { Parent = window })

    local header = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 86), BackgroundTransparency = 1, Parent = window })
    Ui.text(header, "\u{1F465}", 40, { Position = UDim2.fromOffset(24, 18), Size = UDim2.fromOffset(52, 52), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    Ui.text(header, K("party.title"), 26, { Position = UDim2.fromOffset(86, 18), Size = UDim2.new(1, -170, 0, 30), Font = Enum.Font.FredokaOne, TextWrapped = false })
    local subtitle = Ui.text(header, "", 14, { Position = UDim2.fromOffset(86, 50), Size = UDim2.new(1, -170, 0, 20), TextColor3 = T.SubText, TextWrapped = false })
    local close = Ui.button(header, "X", function()
        PartyController.close()
    end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 18), Size = UDim2.fromOffset(48, 48), TextSize = 20 })
    close.Name = "Close"

    -- role explanations
    local roles = Ui.new("Frame", { Position = UDim2.fromOffset(24, 90), Size = UDim2.new(1, -48, 0, 70), BackgroundTransparency = 1, Parent = window })
    Ui.list(roles, 12, Enum.FillDirection.Horizontal)
    for _, role in { "Worker", "CoOwner" } do
        local card = Ui.new("Frame", { Size = UDim2.new(0.5, -6, 1, 0), BackgroundColor3 = ROLE_COLOR[role]:Lerp(T.Card, 0.82), Parent = roles })
        Ui.corner(card, 14)
        Ui.stroke(card, ROLE_COLOR[role]:Lerp(T.Card, 0.4), 1.5)
        Ui.text(card, K("party.role." .. role), 16, { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 20), Font = Enum.Font.FredokaOne, TextColor3 = ROLE_COLOR[role], TextWrapped = false })
        Ui.fit(Ui.text(card, K("party.role_desc." .. role), 14, { Position = UDim2.fromOffset(14, 30), Size = UDim2.new(1, -28, 0, 34), TextColor3 = Color3.fromRGB(186, 194, 211) }))
    end

    local body = Ui.new("Frame", { Position = UDim2.fromOffset(24, 172), Size = UDim2.new(1, -48, 1, -248), BackgroundTransparency = 1, Parent = window })
    local left = Ui.new("Frame", { Size = UDim2.new(0.5, -8, 1, 0), BackgroundTransparency = 1, Parent = body })
    local right = Ui.new("Frame", { Position = UDim2.new(0.5, 8, 0, 0), Size = UDim2.new(0.5, -8, 1, 0), BackgroundTransparency = 1, Parent = body })
    Ui.text(left, K("party.team"), 15, { Size = UDim2.new(1, 0, 0, 22), Font = Enum.Font.FredokaOne, TextColor3 = T.SubText, TextWrapped = false })
    Ui.text(right, K("party.invite_title"), 15, { Size = UDim2.new(1, 0, 0, 22), Font = Enum.Font.FredokaOne, TextColor3 = T.SubText, TextWrapped = false })
    local teamList = Ui.scroll(left, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28) })
    local inviteList = Ui.scroll(right, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28) })
    for _, list in { teamList, inviteList } do
        local layout = list:FindFirstChildOfClass("UIListLayout")
        if layout then
            layout.Padding = UDim.new(0, 8)
        end
    end

    local footer = Ui.new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -18), Size = UDim2.new(1, -48, 0, 48), BackgroundTransparency = 1, Parent = window })
    local leaveButton = Ui.button(footer, "", function()
        send("leave")
    end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(220, 48), BackgroundColor3 = T.RedBg, TextColor3 = T.Red, TextSize = 15 })
    local shareLabel = Ui.text(footer, "", 14, { Size = UDim2.new(1, -240, 1, 0), TextColor3 = T.SubText })

    local function row(parent, order, userId, name, role, height)
        local frame = Ui.new("Frame", { Size = UDim2.new(1, -8, 0, height or 64), BackgroundColor3 = T.Card, LayoutOrder = order, Parent = parent })
        Ui.corner(frame, 14)
        Ui.stroke(frame, (ROLE_COLOR[role] or T.CardStroke):Lerp(T.Card, 0.5), 1.5)
        local pic = avatar(frame, userId, 44)
        pic.Position = UDim2.fromOffset(10, 10)
        Ui.text(frame, name, 15, { Position = UDim2.fromOffset(64, 10), Size = UDim2.new(1, -74, 0, 20), Font = Enum.Font.GothamBold, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
        if role then
            Ui.text(frame, K("party.role." .. role), 14, { Position = UDim2.fromOffset(64, 32), Size = UDim2.new(1, -74, 0, 16), Font = Enum.Font.GothamBold, TextColor3 = ROLE_COLOR[role] or T.SubText, TextWrapped = false })
        end
        return frame
    end

    local function clear(list)
        for _, child in list:GetChildren() do
            if child:IsA("GuiObject") then
                child:Destroy()
            end
        end
    end

    local function render()
        local party = ClientState.get("Party")
        if not party then
            return
        end
        local amOwner = party.Role == "Owner" or party.Role == "Solo"
        subtitle.Text = if party.Role == "Solo"
            then L("party.subtitle_solo")
            else L("party.subtitle", { company = party.CompanyName, n = #party.Members + 1, max = party.Max + 1 })
        shareLabel.Text = L("party.share_note", { n = math.round(party.WorkerShare * 100) })

        clear(teamList)
        row(teamList, 0, party.OwnerId, party.OwnerName .. (if party.OwnerId == player.UserId then "  (" .. L("party.you") .. ")" else ""), "Owner")
        for index, member in party.Members do
            local frame = row(teamList, index, member.UserId, member.Name .. (if member.UserId == player.UserId then "  (" .. L("party.you") .. ")" else ""), member.Role, if amOwner then 104 else 64)
            if amOwner then
                local other = if member.Role == "Worker" then "CoOwner" else "Worker"
                Ui.button(frame, L("party.make." .. other), function()
                    send("setRole", { userId = member.UserId, role = other })
                end, { Position = UDim2.fromOffset(10, 58), Size = UDim2.new(0.62, -14, 0, 38), TextSize = 13, BackgroundColor3 = ROLE_COLOR[other]:Lerp(T.Card, 0.75), TextColor3 = ROLE_COLOR[other] })
                Ui.button(frame, L("party.kick"), function()
                    send("kick", { userId = member.UserId })
                end, { Position = UDim2.new(0.62, 0, 0, 58), Size = UDim2.new(0.38, -10, 0, 38), TextSize = 13, BackgroundColor3 = T.RedBg, TextColor3 = T.Red })
            end
        end

        clear(inviteList)
        local inParty = {}
        inParty[party.OwnerId] = true
        for _, member in party.Members do
            inParty[member.UserId] = true
        end
        local order = 0
        if amOwner and #party.Members < party.Max then
            for _, other in Players:GetPlayers() do
                if other ~= player and not inParty[other.UserId] then
                    order += 1
                    local frame = row(inviteList, order, other.UserId, other.DisplayName, other:GetAttribute("PartyRole"), 104)
                    Ui.button(frame, "\u{2795} " .. L("party.role.Worker"), function()
                        send("invite", { userId = other.UserId, role = "Worker" })
                    end, { Position = UDim2.fromOffset(10, 58), Size = UDim2.new(0.5, -14, 0, 38), TextSize = 13, BackgroundColor3 = ROLE_COLOR.Worker:Lerp(T.Card, 0.75), TextColor3 = ROLE_COLOR.Worker })
                    Ui.button(frame, "\u{2795} " .. L("party.role.CoOwner"), function()
                        send("invite", { userId = other.UserId, role = "CoOwner" })
                    end, { Position = UDim2.new(0.5, 2, 0, 58), Size = UDim2.new(0.5, -12, 0, 38), TextSize = 13, BackgroundColor3 = ROLE_COLOR.CoOwner:Lerp(T.Card, 0.75), TextColor3 = ROLE_COLOR.CoOwner })
                end
            end

            -- Friends on other servers: same buttons, the server sends these cross-server.
            refreshFriends(render)
            local header = false
            for _, friend in friends do
                if not inParty[friend.UserId] and not Players:GetPlayerByUserId(friend.UserId) then
                    if not header then
                        header = true
                        order += 1
                        Ui.text(inviteList, L("party.friends_other"), 13, { Size = UDim2.new(1, -8, 0, 26), LayoutOrder = order, Font = Enum.Font.FredokaOne, TextColor3 = T.SubText, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Bottom })
                    end
                    order += 1
                    local frame = row(inviteList, order, friend.UserId, friend.Name, nil, 104)
                    Ui.text(frame, L("party.other_server"), 14, { Position = UDim2.fromOffset(64, 32), Size = UDim2.new(1, -74, 0, 16), Font = Enum.Font.GothamBold, TextColor3 = T.SubText, TextWrapped = false })
                    Ui.button(frame, "\u{2795} " .. L("party.role.Worker"), function()
                        send("invite", { userId = friend.UserId, role = "Worker" })
                    end, { Position = UDim2.fromOffset(10, 58), Size = UDim2.new(0.5, -14, 0, 38), TextSize = 13, BackgroundColor3 = ROLE_COLOR.Worker:Lerp(T.Card, 0.75), TextColor3 = ROLE_COLOR.Worker })
                    Ui.button(frame, "\u{2795} " .. L("party.role.CoOwner"), function()
                        send("invite", { userId = friend.UserId, role = "CoOwner" })
                    end, { Position = UDim2.new(0.5, 2, 0, 58), Size = UDim2.new(0.5, -12, 0, 38), TextSize = 13, BackgroundColor3 = ROLE_COLOR.CoOwner:Lerp(T.Card, 0.75), TextColor3 = ROLE_COLOR.CoOwner })
                end
            end
        end
        if order == 0 then
            Ui.text(inviteList, if amOwner then L("party.nobody") else L("party.member_note"), 14, { Size = UDim2.new(1, -8, 0, 60), TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Center })
        end

        leaveButton.Visible = party.Role ~= "Solo"
        leaveButton.Text = if party.Role == "Owner" then L("party.disband") else L("party.leave")
    end
    ClientState.observe("Party", render)
    Players.PlayerAdded:Connect(render)
    Players.PlayerRemoving:Connect(function()
        task.defer(render)
    end)

    local function fit()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        scale.Scale = math.clamp(math.min((viewport.X - 24) / 720, (viewport.Y - 24) / 560), 0.5, 1.2)
    end

    local isOpen = false
    function PartyController.open()
        if isOpen then
            return
        end
        isOpen = true
        fit()
        render()
        dim.Visible = true
        window.Visible = true
        scale.Scale *= 0.9
        Anim.tween(scale, 0.25, { Scale = scale.Scale / 0.9 }, Enum.EasingStyle.Back)
        UiBus.set("PartyOpen", true)
    end
    function PartyController.close()
        if not isOpen then
            return
        end
        isOpen = false
        dim.Visible = false
        window.Visible = false
        UiBus.set("PartyOpen", false)
    end
    UiBus.register("ToggleParty", function()
        if isOpen then
            PartyController.close()
        else
            PartyController.open()
        end
    end)
    dim.Activated:Connect(PartyController.close)
    UserInputService.InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode == Enum.KeyCode.Escape and isOpen then
            PartyController.close()
        end
    end)

    -- Invite popup ---------------------------------------------------------------------------
    local popup = Ui.new("Frame", {
        Name = "Invite",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, -220),
        Size = UDim2.fromOffset(520, 150),
        BackgroundColor3 = T.Surface,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(popup, 20)
    local popupStroke = Ui.stroke(popup, ROLE_COLOR.CoOwner, 2.5)
    local popupScale = Ui.new("UIScale", { Parent = popup })
    local popupPic = Ui.new("ImageLabel", { Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(64, 64), BackgroundColor3 = T.Tile, Parent = popup })
    Ui.corner(popupPic, 32)
    local popupTitle = Ui.text(popup, "", 18, { Position = UDim2.fromOffset(94, 16), Size = UDim2.new(1, -110, 0, 24), Font = Enum.Font.FredokaOne, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
    local popupBody = Ui.text(popup, "", 14, { Position = UDim2.fromOffset(94, 42), Size = UDim2.new(1, -110, 0, 36), TextColor3 = T.SubText })
    local timerBack = Ui.new("Frame", { Position = UDim2.new(0, 16, 1, -8), Size = UDim2.new(1, -32, 0, 4), BackgroundColor3 = T.Tile, Parent = popup })
    Ui.corner(timerBack, 2)
    local timerFill = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = ROLE_COLOR.CoOwner, Parent = timerBack })
    Ui.corner(timerFill, 2)
    local current = nil
    local function hidePopup()
        current = nil
        Anim.tween(popup, 0.25, { Position = UDim2.new(0.5, 0, 0, -220) })
        task.delay(0.3, function()
            if not current then
                popup.Visible = false
            end
        end)
    end
    local acceptButton = Ui.button(popup, "\u{2714} " .. L("party.accept"), function()
        if current then
            local id = current.UserId
            hidePopup()
            send("accept", { userId = id })
        end
    end, { Position = UDim2.new(0, 94, 1, -58), Size = UDim2.new(0.5, -60, 0, 44), BackgroundColor3 = T.GreenBg, TextColor3 = T.Green, TextSize = 16 })
    acceptButton.Name = "Accept"
    local declineButton = Ui.button(popup, L("party.decline"), function()
        if current then
            local id = current.UserId
            hidePopup()
            send("decline", { userId = id })
        end
    end, { Position = UDim2.new(0.5, 44, 1, -58), Size = UDim2.new(0.5, -60, 0, 44), BackgroundColor3 = T.Tile, TextColor3 = T.SubText, TextSize = 16 })
    declineButton.Name = "Decline"

    Remotes.get("PartyInvite").OnClientEvent:Connect(function(info)
        if type(info) ~= "table" then
            return
        end
        current = info
        local color = ROLE_COLOR[info.Role] or ROLE_COLOR.Worker
        popupStroke.Color = color
        timerFill.BackgroundColor3 = color
        popupTitle.Text = L("party.invite_from", { name = info.Name })
        popupBody.Text = L(if info.CrossServer then "party.invite_body_cross" else "party.invite_body", { company = info.CompanyName, role = L("party.role." .. info.Role) })
        popupPic.Image = ""
        task.spawn(function()
            local ok, content = pcall(Players.GetUserThumbnailAsync, Players, info.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
            if ok and current == info then
                popupPic.Image = content
            end
        end)
        local viewport = Workspace.CurrentCamera.ViewportSize
        popupScale.Scale = math.clamp((viewport.X - 24) / 520, 0.6, 1.1)
        popup.Visible = true
        popup.Position = UDim2.new(0.5, 0, 0, -220)
        Anim.tween(popup, 0.4, { Position = UDim2.new(0.5, 0, 0, 96) }, Enum.EasingStyle.Back)
        Sfx.play("Notify")
        timerFill.Size = UDim2.fromScale(1, 1)
        Anim.tween(timerFill, info.Seconds or 60, { Size = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Linear)
        task.delay(info.Seconds or 60, function()
            if current == info then
                hidePopup()
            end
        end)
    end)
end

return PartyController
