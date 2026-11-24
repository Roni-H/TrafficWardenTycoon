--!nonstrict
-- Kauppa: the player's level, what opens next, and every upgrade money can buy.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared:WaitForChild("Progression"))
local Upgrades = require(Shared:WaitForChild("Upgrades"))

local Section = { Id = "Shop", Name = "Kauppa", Icon = "\u{1F6D2}" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    Ui.header(scroll, "Kauppa", "Taso antaa luvan ostaa, raha ostaa. Päivitykset vaikuttavat heti.", 1)

    local levelCard = Ui.card(scroll, { LayoutOrder = 2 })
    local levelTitle = Ui.text(levelCard, "", 17, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 1 })
    local _, levelFill = Ui.bar(levelCard, 0, T.Blue, { Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 2 })
    local nextLabel = Ui.text(levelCard, "", 12, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
    })

    Ui.sectionTitle(scroll, "PÄIVITYKSET", 3)
    local grid = Ui.grid(scroll, 3, 200, 12, { LayoutOrder = 4 })

    -- Cards are built once and only updated, so buying doesn't make the page jump.
    local cards = {}
    for index, id in Config.UpgradeOrder do
        local upgrade = Config.Upgrades[id]
        local frame = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = index, Parent = grid })
        Ui.corner(frame, 12)
        local stroke = Ui.stroke(frame)
        Ui.padding(frame, 12)
        Ui.list(frame, 4)
        Ui.text(frame, upgrade.Icon .. "  " .. upgrade.DisplayName, 15, { Font = Enum.Font.GothamBold, LayoutOrder = 1 })
        Ui.text(frame, upgrade.Description, 11, { TextColor3 = T.SubText, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2 })
        local tier = Ui.row(frame, "Taso", "", { LayoutOrder = 3 })
        local now = Ui.row(frame, "Nyt", "", { LayoutOrder = 4 })
        local after = Ui.row(frame, "Seuraava", "", { LayoutOrder = 5 })
        after.TextColor3 = T.Green
        local button = Ui.button(frame, "", function()
            ctx.action("buyUpgrade", { id = id })
        end, { LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 32), TextSize = 13 })
        cards[id] = { Stroke = stroke, Tier = tier, Now = now, After = after, Button = button }
    end

    return {
        render = function(s)
            local needed = Progression.xpForNext(s.Level)
            levelTitle.Text = if needed
                then string.format("Taso %d  \u{b7}  %d / %d XP", s.Level, s.XP, needed)
                else string.format("Taso %d  \u{b7}  Korkein taso", s.Level)
            levelFill.Size = UDim2.fromScale(if needed then s.XP / needed else 1, 1)
            nextLabel.Text = if needed
                then "Tasolla " .. s.Level + 1 .. " aukeaa: " .. table.concat(Progression.unlocksAt(s.Level + 1), ", ")
                else "Kaikki on avattu."

            for id, card in cards do
                local upgrade = Config.Upgrades[id]
                local tier = s.Upgrades[id] or 0
                local cost = Upgrades.getCost(id, tier)
                local unlockLevel = Progression.upgradeUnlockLevel(id, tier)
                card.Tier.Text = tier .. " / " .. upgrade.MaxLevel
                card.Now.Text = if tier > 0 then Upgrades.effectText(id, tier) else "-"
                card.After.Text = if cost then Upgrades.effectText(id, tier + 1) else "-"
                local background, color = T.Tile, T.Muted
                if not cost then
                    card.Button.Text = "\u{2713} Täysillä"
                    color = T.Green
                elseif s.Level < unlockLevel then
                    card.Button.Text = "\u{1F512} Aukeaa tasolla " .. unlockLevel
                else
                    card.Button.Text = "Osta  \u{b7}  " .. Format.money(cost)
                    if s.Balance >= cost then
                        background, color = T.GreenBg, T.Green
                    end
                end
                card.Button.BackgroundColor3 = background
                card.Button.TextColor3 = color
                card.Stroke.Color = if color == T.Green and cost then T.Green else T.CardStroke
            end
        end,
    }
end

return Section
