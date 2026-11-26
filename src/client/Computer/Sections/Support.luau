--!nonstrict
-- Support: customer complaints and appeals. Compare the customer's claim to the
-- evidence, then cancel the ticket (approve) or keep it (reject). Wrong calls cost
-- reputation - and a wrongly kept ticket is later overturned in court.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local Section = { Id = "Support", Name = K("section.Support"), Icon = "\u{1F4E8}" }

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local selectedId = nil

    local left = Ui.scroll(page, { Size = UDim2.new(0.38, 0, 1, 0) })
    Ui.padding(left, 18, 14)
    local right = Ui.scroll(page, { Position = UDim2.fromScale(0.38, 0), Size = UDim2.new(0.62, 0, 1, 0) })
    Ui.padding(right, 18, 16)
    Ui.new("Frame", {
        Position = UDim2.fromScale(0.38, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = T.CardStroke,
        BorderSizePixel = 0,
        Parent = page,
    })

    Ui.header(left, K("section.Support"), K("support.subtitle"), 1)
    local list = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        Parent = left,
    })
    Ui.list(list, 6)

    local function renderDetail(complaint)
        Ui.clear(right)
        if not complaint then
            Ui.emptyState(right, "\u{1F4E8}", L("support.hint"))
            return
        end
        local ticket = complaint.Ticket
        local open = complaint.Status == "Open"
        Ui.header(right, L("support.title", { plate = ticket.Plate }), complaint.Customer .. "  \u{b7}  " .. GameClock.text(complaint.CreatedAt), 1)

        local quote = Ui.card(right, { LayoutOrder = 2, BackgroundColor3 = T.BlueBg })
        Ui.text(quote, "\u{201C}" .. Locale.resolve(complaint.Message) .. "\u{201D}", 14, {
            Font = Enum.Font.GothamMedium,
            TextColor3 = T.Text,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
        })

        local info = Ui.card(right, { LayoutOrder = 3 })
        Ui.sectionTitle(info, L("support.ticket", { id = ticket.Id }), 0)
        Ui.row(info, L("label.violation"), Locale.resolve(ticket.ViolationName), { LayoutOrder = 1 })
        Ui.row(info, L("label.location"), Locale.resolve(ticket.Location), { LayoutOrder = 2 })
        Ui.row(info, L("label.issuer"), Locale.resolve(ticket.Issuer), { LayoutOrder = 3 })
        Ui.row(info, L("label.amount"), Format.money(ticket.Amount), { LayoutOrder = 4 })
        local payment = Ui.row(info, L("label.payment"), Locale.resolve(ticket.Evidence.Payment), { LayoutOrder = 5 })
        payment.TextColor3 = if ticket.Evidence.PaymentValid then T.Red else T.Text
        local permit = Ui.row(info, L("label.permits"), Locale.resolve(ticket.Evidence.Permit), { LayoutOrder = 6 })
        permit.TextColor3 = if ticket.Evidence.PermitValid then T.Red else T.Text

        Ui.sectionTitle(right, L("label.photos_caps"), 4)
        Ui.evidence(right, ticket.Evidence, 5)

        if open then
            local buttons = Ui.grid(right, 2, 44, 10, { LayoutOrder = 6 })
            Ui.button(buttons, "\u{2713} " .. L("support.approve"), function()
                ctx.action("resolveComplaint", { id = complaint.Id, decision = "approve" })
            end, { BackgroundColor3 = T.GreenBg, TextColor3 = T.Green, TextSize = 13 })
            Ui.button(buttons, "\u{D7} " .. L("support.reject"), function()
                ctx.action("resolveComplaint", { id = complaint.Id, decision = "reject" })
            end, { BackgroundColor3 = T.RedBg, TextColor3 = T.Red, TextSize = 13 })
            Ui.text(right, L("support.note"), 12, {
                TextColor3 = T.SubText,
                LayoutOrder = 7,
            })
        else
            local result = Ui.card(right, { LayoutOrder = 6 })
            Ui.row(result, L("support.decision"), if complaint.Decision == "approve" then L("support.approved") else L("support.rejected"))
            Ui.row(result, L("support.handler"), complaint.ResolvedBy or "-")
            Ui.row(result, L("support.outcome"), Locale.resolve(complaint.Outcome or "-"))
        end
    end

    return {
        onShow = function(args)
            if args and args.select then
                selectedId = args.select
            end
        end,
        render = function(s)
            Ui.clear(list)
            local selected = nil
            local order = 0
            local function add(complaint)
                order += 1
                if complaint.Id == selectedId then
                    selected = complaint
                end
                local open = complaint.Status == "Open"
                local button = Ui.new("TextButton", {
                    BackgroundColor3 = if complaint.Id == selectedId then T.BlueBg else T.Card,
                    BorderSizePixel = 0,
                    AutoButtonColor = true,
                    Text = "",
                    Size = UDim2.new(1, 0, 0, 62),
                    LayoutOrder = order,
                    Parent = list,
                })
                Ui.corner(button, 14)
                Ui.stroke(button, if open then T.Amber:Lerp(T.Card, 0.5) else T.CardStroke)
                Ui.text(button, complaint.Ticket.Plate .. "  \u{b7}  " .. complaint.Customer, 13, {
                    Position = UDim2.fromOffset(14, 10),
                    Size = UDim2.new(1, -110, 0, 18),
                    Font = Enum.Font.GothamBold,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                Ui.text(button, Locale.resolve(complaint.Message), 12, {
                    Position = UDim2.fromOffset(14, 34),
                    Size = UDim2.new(1, -28, 0, 16),
                    TextColor3 = T.SubText,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                local badgeText, tone = L("ticket.status.open"), "warn"
                if not open then
                    badgeText = if complaint.Decision == "approve" then L("ticket.status.cancelled") else L("status.rejected")
                    tone = "none"
                end
                Ui.badge(button, badgeText, tone, {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, -10, 0, 8),
                })
                button.Activated:Connect(function()
                    selectedId = complaint.Id
                    ctx.rerender()
                end)
            end
            for _, complaint in s.Complaints do
                if complaint.Status == "Open" then
                    add(complaint)
                end
            end
            for _, complaint in s.Complaints do
                if complaint.Status ~= "Open" then
                    add(complaint)
                end
            end
            if order == 0 then
                Ui.text(list, L("support.empty"), 13, { TextColor3 = T.SubText })
            end
            renderDetail(selected)
        end,
    }
end

return Section
