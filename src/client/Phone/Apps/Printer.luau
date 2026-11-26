--!nonstrict
-- Printer: the Bluetooth thermal printer that prints the parking-fine slip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "Printer",
    Name = K("app.Printer.name"),
    Icon = "\u{1F5A8}\u{FE0F}",
    Color = Color3.fromRGB(84, 96, 118),
    Title = K("app.Printer.title"),
}

local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))

local PRINT_SECONDS = 1.6

function App.build(page, ctx)
    local Ui, State = ctx.Ui, ctx.State
    local T = Ui.Theme
    local TweenService = game:GetService("TweenService")
    local scroll = Ui.scroll(page)
    local paper = 100

    local status = Ui.card(scroll, { LayoutOrder = 1 })
    Ui.text(status, K("printer.model"), 15, { Font = Enum.Font.GothamBold })
    local link = Ui.row(status, K("printer.link"), Locale.format("Bluetooth \u{b7} {text}", { text = K("printer.connected") }))
    link.TextColor3 = T.Green
    Ui.row(status, K("printer.battery"), K("common.percent", { n = 76 }))
    local paperValue = Ui.row(status, K("printer.paper"), "")

    local progressCard = Ui.card(scroll, { LayoutOrder = 2, Visible = false })
    local progressLabel = Ui.text(progressCard, "", 13, { Font = Enum.Font.GothamBold })
    local bar = Ui.new("Frame", {
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 8),
        Parent = progressCard,
    })
    Ui.corner(bar, 4)
    local fill = Ui.new("Frame", {
        BackgroundColor3 = T.Green,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(0, 1),
        Parent = bar,
    })
    Ui.corner(fill, 4)

    local empty = Ui.emptyState(scroll, "\u{1F5A8}\u{FE0F}", K("printer.empty"))
    empty.LayoutOrder = 3

    -- Receipt preview (white thermal paper).
    local receipt = Ui.new("Frame", {
        BackgroundColor3 = Color3.fromRGB(250, 250, 246),
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 4,
        Parent = scroll,
    })
    Ui.corner(receipt, 6)
    Ui.padding(receipt, 16, 16)
    Ui.list(receipt, 2)
    local receiptLines = {}
    local function line(order, size, bold)
        local label = Ui.text(receipt, "", size, {
            Font = if bold then Enum.Font.GothamBold else Enum.Font.Code,
            TextColor3 = Color3.fromRGB(20, 20, 20),
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = order,
        })
        table.insert(receiptLines, label)
        return label
    end
    local title = line(1, 13, true)
    title.TextXAlignment = Enum.TextXAlignment.Center
    Locale.bind(title, "Text", K("printer.slip_title"))
    local subtitle = line(2, 10, false)
    subtitle.TextXAlignment = Enum.TextXAlignment.Center
    Locale.bind(subtitle, "Text", Locale.format("{a} \u{b7} {b}", { a = K("printer.authority"), b = K("zone.name") }))
    line(3, 11, false).Text = "------------------------------"
    local numberLine = line(4, 11, false)
    local timeLine = line(5, 11, false)
    local plateLine = line(6, 11, false)
    local reasonLine = line(7, 11, false)
    local placeLine = line(8, 11, false)
    local wardenLine = line(9, 11, false)
    line(10, 11, false).Text = "------------------------------"
    local footer = line(11, 10, false)
    Locale.bind(footer, "Text", K("printer.footer"))

    local printing = false
    local reprint = Ui.button(scroll, Locale.format("\u{1F5A8}\u{FE0F}  {text}", { text = K("printer.again") }), nil, { LayoutOrder = 5, Variant = "primary" })

    local function render()
        local ticket = State.LastTicket
        empty.Visible = ticket == nil
        receipt.Visible = ticket ~= nil
        reprint.Visible = ticket ~= nil
        paperValue.Text = L("common.percent", { n = paper })
        if not ticket then
            return
        end
        numberLine.Text = L("printer.number") .. ": " .. ticket.TicketNo
        timeLine.Text = L("label.time") .. ": " .. GameClock.text(ticket.IssuedAt)
        plateLine.Text = L("label.plate") .. ": " .. ticket.Plate
        reasonLine.Text = L("label.violation") .. ": " .. Locale.resolve(ticket.ViolationName)
        placeLine.Text = L("label.location") .. ": " .. Locale.resolve(ticket.Location)
        wardenLine.Text = L("printer.warden") .. ": " .. ctx.Player.DisplayName
    end

    local function runPrint()
        if printing or not State.LastTicket then
            return
        end
        printing = true
        ctx.Sfx.play("Send")
        progressCard.Visible = true
        Locale.bind(progressLabel, "Text", K("printer.sending"))
        progressLabel.TextColor3 = T.Text
        fill.Size = UDim2.fromScale(0, 1)
        local tween = TweenService:Create(fill, TweenInfo.new(PRINT_SECONDS, Enum.EasingStyle.Linear), {
            Size = UDim2.fromScale(1, 1),
        })
        tween.Completed:Once(function()
            paper = math.max(paper - 2, 0)
            paperValue.Text = L("common.percent", { n = paper })
            Locale.bind(progressLabel, "Text", Locale.format("\u{2713} {text}", { text = K("printer.done") }))
            progressLabel.TextColor3 = T.Green
            printing = false
            ctx.Sfx.play("Success")
        end)
        tween:Play()
    end
    reprint.Activated:Connect(runPrint)

    State.Changed:Connect(render)
    render()

    return {
        onShow = function(args)
            render()
            if args and args.print then
                runPrint()
            elseif not printing then
                progressCard.Visible = false
            end
        end,
    }
end

return App
