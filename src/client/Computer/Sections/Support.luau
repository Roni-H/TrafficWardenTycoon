--!nonstrict
-- Asiakaspalvelu: customer complaints and appeals. Compare the customer's claim to the
-- evidence, then cancel the ticket (approve) or keep it (reject). Wrong calls cost
-- reputation - and a wrongly kept ticket is later overturned in court.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))

local Section = { Id = "Support", Name = "Asiakaspalvelu", Icon = "\u{1F4E8}" }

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

    Ui.header(left, "Asiakaspalvelu", "Valitukset ja oikaisupyynn\u{f6}t", 1)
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
            Ui.emptyState(right, "\u{1F4E8}", "Valitse valitus vasemmalta.\n\nVertaa asiakkaan v\u{e4}itett\u{e4} todisteisiin: puuttuuko kuvia, oliko maksu tai lupa voimassa?")
            return
        end
        local ticket = complaint.Ticket
        local open = complaint.Status == "Open"
        Ui.header(right, "Valitus: " .. ticket.Plate, complaint.Customer .. "  \u{b7}  " .. GameClock.text(complaint.CreatedAt), 1)

        local quote = Ui.card(right, { LayoutOrder = 2, BackgroundColor3 = T.BlueBg })
        Ui.text(quote, "\u{201C}" .. complaint.Message .. "\u{201D}", 14, {
            Font = Enum.Font.GothamMedium,
            TextColor3 = T.Text,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
        })

        local info = Ui.card(right, { LayoutOrder = 3 })
        Ui.sectionTitle(info, "SAKKO " .. ticket.Id, 0)
        Ui.row(info, "Rikkomus", ticket.ViolationName, { LayoutOrder = 1 })
        Ui.row(info, "Sijainti", ticket.Location, { LayoutOrder = 2 })
        Ui.row(info, "Kirjoittaja", ticket.Issuer, { LayoutOrder = 3 })
        Ui.row(info, "Summa", Format.money(ticket.Amount), { LayoutOrder = 4 })
        local payment = Ui.row(info, "Maksutiedot", ticket.Evidence.Payment, { LayoutOrder = 5 })
        payment.TextColor3 = if string.find(ticket.Evidence.Payment, "voimassa") then T.Red else T.Text
        local permit = Ui.row(info, "Luvat", ticket.Evidence.Permit, { LayoutOrder = 6 })
        permit.TextColor3 = if string.find(ticket.Evidence.Permit, "Ei ") then T.Text else T.Red

        Ui.sectionTitle(right, "TODISTEKUVAT", 4)
        Ui.evidence(right, ticket.Evidence, 5)

        if open then
            local buttons = Ui.grid(right, 2, 40, 10, { LayoutOrder = 6 })
            Ui.button(buttons, "\u{2713} Hyv\u{e4}ksy valitus \u{2013} peru sakko", function()
                ctx.action("resolveComplaint", { id = complaint.Id, decision = "approve" })
            end, { BackgroundColor3 = T.GreenBg, TextColor3 = T.Green, TextSize = 13 })
            Ui.button(buttons, "\u{D7} Hylk\u{e4}\u{e4} valitus \u{2013} sakko voimaan", function()
                ctx.action("resolveComplaint", { id = complaint.Id, decision = "reject" })
            end, { BackgroundColor3 = T.RedBg, TextColor3 = T.Red, TextSize = 13 })
            Ui.text(right, "Hyv\u{e4}ksytty valitus palauttaa sakon summan asiakkaalle.", 11, {
                TextColor3 = T.SubText,
                LayoutOrder = 7,
            })
        else
            local result = Ui.card(right, { LayoutOrder = 6 })
            Ui.row(result, "P\u{e4}\u{e4}t\u{f6}s", if complaint.Decision == "approve" then "Hyv\u{e4}ksytty (sakko peruttu)" else "Hyl\u{e4}tty (sakko voimassa)")
            Ui.row(result, "K\u{e4}sittelij\u{e4}", complaint.ResolvedBy or "-")
            Ui.row(result, "Lopputulos", complaint.Outcome or "-")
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
                    Size = UDim2.new(1, 0, 0, 58),
                    LayoutOrder = order,
                    Parent = list,
                })
                Ui.corner(button, 10)
                Ui.stroke(button, if open then T.Amber:Lerp(T.Card, 0.5) else T.CardStroke)
                Ui.text(button, complaint.Ticket.Plate .. "  \u{b7}  " .. complaint.Customer, 13, {
                    Position = UDim2.fromOffset(12, 8),
                    Size = UDim2.new(1, -100, 0, 18),
                    Font = Enum.Font.GothamBold,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                Ui.text(button, complaint.Message, 11, {
                    Position = UDim2.fromOffset(12, 30),
                    Size = UDim2.new(1, -24, 0, 16),
                    TextColor3 = T.SubText,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                local badgeText, tone = "AVOIN", "warn"
                if not open then
                    badgeText = if complaint.Decision == "approve" then "PERUTTU" else "HYL\u{c4}TTY"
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
                Ui.text(list, "Ei valituksia. Hyv\u{e4}\u{e4} ty\u{f6}t\u{e4}!", 13, { TextColor3 = T.SubText })
            end
            renderDetail(selected)
        end,
    }
end

return Section
