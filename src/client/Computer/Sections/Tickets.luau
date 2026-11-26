--!nonstrict
-- Tickets: every ticket of the company - search by plate, filter by status, open a ticket
-- to see the evidence photos and payment data, cancel it if needed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local Section = { Id = "Tickets", Name = K("section.Tickets"), Icon = "\u{1F9FE}" }

local FILTERS = { "All", "Open", "Paid", "Cancelled" } -- texts tickets.filter.<id>
local MAX_ROWS = 60

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    Ui.header(scroll, K("section.Tickets"), K("tickets.subtitle"), 1)

    local filter = "All"
    local selectedId = nil

    local tools = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 2, Parent = scroll })
    local search = Ui.new("TextBox", {
        Size = UDim2.new(0, 240, 1, 0),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Font = Enum.Font.GothamBold,
        PlaceholderText = Locale.format("\u{1F50D}  {text}", { text = K("tickets.search") }),
        PlaceholderColor3 = T.Muted,
        Text = "",
        TextSize = 13,
        TextColor3 = T.Text,
        Parent = tools,
    })
    Ui.corner(search, 8)
    Ui.stroke(search)
    local filterRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(256, 4),
        Size = UDim2.new(1, -256, 0, 26),
        Parent = tools,
    })
    Ui.list(filterRow, 6, Enum.FillDirection.Horizontal)
    local filterButtons = {}
    for index, id in FILTERS do
        filterButtons[id] = Ui.smallButton(filterRow, K("tickets.filter." .. id), nil, function()
            filter = id
            ctx.rerender()
        end, { LayoutOrder = index })
    end
    local countLabel = Ui.text(tools, "", 12, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 160, 1, 0),
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = T.SubText,
    })

    local detail = Ui.card(scroll, { LayoutOrder = 3, Visible = false })

    local COLUMNS = {
        { Text = K("column.number"), Width = 0.12 },
        { Text = K("column.plate"), Width = 0.11 },
        { Text = K("column.amount"), Width = 0.09 },
        { Text = K("column.issuer"), Width = 0.19 },
        { Text = K("column.location"), Width = 0.23 },
        { Text = K("column.time"), Width = 0.1 },
        { Text = K("column.photos"), Width = 0.06 },
        { Text = K("column.status"), Width = 0.1 },
    }
    Ui.tableHeader(scroll, COLUMNS, 4)
    local list = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 5,
        Parent = scroll,
    })
    Ui.list(list, 4)

    search:GetPropertyChangedSignal("Text"):Connect(function()
        ctx.rerender()
    end)

    local function renderDetail(ticket)
        Ui.clear(detail)
        detail.Visible = ticket ~= nil
        if not ticket then
            return
        end
        local status, tone = Ui.ticketStatus(ticket)
        local top = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = detail })
        Ui.text(top, ticket.Plate .. "   " .. ticket.Id, 20, { Font = Enum.Font.GothamBold, Size = UDim2.new(0.6, 0, 1, 0) })
        local actions = Ui.new("Frame", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.new(0.4, 0, 1, 0),
            BackgroundTransparency = 1,
            Parent = top,
        })
        local actionList = Ui.list(actions, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
        actionList.VerticalAlignment = Enum.VerticalAlignment.Center
        Ui.badge(actions, status, tone, { LayoutOrder = 1 })
        if ticket.Status ~= "Cancelled" then
            Ui.smallButton(actions, L("tickets.cancel"), "bad", function()
                ctx.action("cancelTicket", { id = ticket.Id })
            end, { LayoutOrder = 2 })
        end
        Ui.smallButton(actions, L("common.close"), nil, function()
            selectedId = nil
            ctx.rerender()
        end, { LayoutOrder = 3 })

        local info = Ui.grid(detail, 2, 22, 4, { LayoutOrder = 2 })
        Ui.row(info, L("label.violation"), Locale.resolve(ticket.ViolationName))
        Ui.row(info, L("label.amount"), Format.money(ticket.Amount))
        Ui.row(info, L("label.location"), Locale.resolve(ticket.Location))
        Ui.row(info, L("label.issuer"), Locale.resolve(ticket.Issuer))
        Ui.row(info, L("label.time"), GameClock.text(ticket.IssuedAt))
        Ui.row(info, L("label.payment"), Locale.resolve(ticket.Evidence.Payment))
        Ui.row(info, L("label.permit"), Locale.resolve(ticket.Evidence.Permit))
        Ui.row(info, L("label.photos"), (ticket.Evidence.Photos or 0) .. " / 3")
        Ui.sectionTitle(detail, L("label.photos_caps"), 3)
        Ui.evidence(detail, ticket.Evidence, 4)
    end

    return {
        onShow = function(args)
            if args and args.select then
                selectedId = args.select
                filter = "All"
                search.Text = ""
            end
        end,
        render = function(s)
            for id, button in filterButtons do
                local active = id == filter
                button.BackgroundColor3 = if active then T.BlueBg else T.Tile
                button.TextColor3 = if active then T.Blue else T.Text
            end
            local query = string.upper(string.gsub(search.Text, "%s", ""))
            local selected = nil
            local shown, matched = 0, 0
            Ui.clear(list)
            for _, ticket in s.Tickets do
                if ticket.Id == selectedId then
                    selected = ticket
                end
                if filter ~= "All" and ticket.Status ~= filter then
                    continue
                end
                if query ~= "" and not string.find(string.upper(ticket.Plate), query, 1, true) then
                    continue
                end
                matched += 1
                if shown >= MAX_ROWS then
                    continue
                end
                shown += 1
                local status, tone = Ui.ticketStatus(ticket)
                local photos = ticket.Evidence.Photos or 0
                Ui.tableRow(list, {
                    { Text = ticket.Id, Width = 0.12, Color = T.SubText },
                    { Text = ticket.Plate, Width = 0.11, Bold = true },
                    { Text = Format.money(ticket.Amount), Width = 0.09 },
                    { Text = Locale.resolve(ticket.Issuer), Width = 0.19 },
                    { Text = Locale.resolve(ticket.Location), Width = 0.23, Color = T.SubText },
                    { Text = GameClock.text(ticket.IssuedAt), Width = 0.1, Color = T.SubText },
                    { Text = photos .. "/3", Width = 0.06, Color = if photos >= 3 then T.Green else T.Red },
                    { Width = 0.1, Badge = { Text = status, Tone = tone } },
                }, function()
                    selectedId = ticket.Id
                    ctx.rerender()
                end, {
                    LayoutOrder = shown,
                    BackgroundColor3 = if ticket.Id == selectedId then T.BlueBg else T.Card,
                })
            end
            if matched == 0 then
                Ui.text(list, if #s.Tickets == 0 then L("tickets.empty") else L("tickets.no_results"), 13, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 30),
                })
            end
            countLabel.Text = L("tickets.count", { n = matched }) .. (if matched > shown then " (" .. L("tickets.shown", { n = shown }) .. ")" else "")
            renderDetail(selected)
        end,
    }
end

return Section
